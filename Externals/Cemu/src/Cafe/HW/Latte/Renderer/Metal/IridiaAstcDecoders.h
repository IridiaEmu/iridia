#pragma once
#include <chrono>
#include <atomic>
#include <dispatch/dispatch.h>
#include "Cafe/HW/Latte/Core/LatteTextureLoader.h"
#include "Cafe/HW/Latte/Core/IridiaAstc.h"

// Iridia study (IRIDIA_BC_ASTC=1, only where the GPU has no BC): texture decoders that transcode BC1-BC5 (unorm)
// blocks to ASTC 4x4 blocks at upload, instead of decoding them to 32-bit float texels.
template<IridiaAstc::Src SRC, bool SRGB>
class TextureDecoder_BC_To_ASTC : public TextureDecoder, public SingletonClass<TextureDecoder_BC_To_ASTC<SRC, SRGB>>
{
public:
	sint32 getBytesPerTexel(LatteTextureLoaderCtx* textureLoader) override { return 16; }
	sint32 getTexelCountX(LatteTextureLoaderCtx* textureLoader) override { return (textureLoader->width + 3) / 4; }
	sint32 getTexelCountY(LatteTextureLoaderCtx* textureLoader) override { return (textureLoader->height + 3) / 4; }

	void decode(LatteTextureLoaderCtx* textureLoader, uint8* outputData) override
	{
		// IRIDIA_ASTC_MEASURE=1: also compute the error of every block (slower; for the PSNR in IRIDIA_ASTC lines)
		static const bool s_measure = iridia_getenv("IRIDIA_ASTC_MEASURE") != nullptr;
		const auto t0 = std::chrono::steady_clock::now();
		const sint32 blocksPerRow = (textureLoader->width + 3) / 4;
		uint64 se = 0, n = 0;
		if (!TranscodeParallel(textureLoader, outputData, blocksPerRow, se, n))
		for (sint32 y = 0; y < textureLoader->height; y += textureLoader->stepY)
		{
			for (sint32 x = 0; x < textureLoader->width; x += textureLoader->stepX)
			{
				uint8* blockData = LatteTextureLoader_GetInput(textureLoader, x, y);
				se += IridiaAstc::TranscodeBlock(SRC, blockData, outputData + ((x / 4) + (y / 4) * blocksPerRow) * 16, SRGB, s_measure);
				n++;
			}
		}
		auto& st = IridiaAstc::g_stats[(int)SRC];
		st.blocks += n; st.se += se;
		st.ns += (uint64)std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now() - t0).count();
	}

	// Big textures are transcoded in bands of block rows on worker threads. Each band gets its own copy of the
	// loader context, since the tiled address lookup caches state in it.
	struct ParallelJob { LatteTextureLoaderCtx* ctx; uint8* out; sint32 blocksPerRow, rowsPerBand; std::atomic<uint64> se{0}, n{0}; };
	static void ParallelBand(void* context, size_t band)
	{
		auto* job = (ParallelJob*)context;
		LatteTextureLoaderCtx local = *job->ctx;
		static const bool s_measure = iridia_getenv("IRIDIA_ASTC_MEASURE") != nullptr;
		const sint32 y0 = (sint32)band * job->rowsPerBand * local.stepY;
		const sint32 y1 = std::min<sint32>(local.height, y0 + job->rowsPerBand * local.stepY);
		uint64 se = 0, n = 0;
		for (sint32 y = y0; y < y1; y += local.stepY)
			for (sint32 x = 0; x < local.width; x += local.stepX)
			{
				uint8* blockData = LatteTextureLoader_GetInput(&local, x, y);
				se += IridiaAstc::TranscodeBlock(SRC, blockData, job->out + ((x / 4) + (y / 4) * job->blocksPerRow) * 16, SRGB, s_measure);
				n++;
			}
		job->se += se;
		job->n += n;
	}

	static bool TranscodeParallel(LatteTextureLoaderCtx* textureLoader, uint8* outputData, sint32 blocksPerRow, uint64& se, uint64& n)
	{
		const sint32 blockRows = (textureLoader->height + textureLoader->stepY - 1) / textureLoader->stepY;
		if ((sint64)blockRows * blocksPerRow < 4096)
			return false;
		ParallelJob job;
		job.ctx = textureLoader;
		job.out = outputData;
		job.blocksPerRow = blocksPerRow;
		job.rowsPerBand = std::max<sint32>(4, blockRows / 16);
		const size_t bands = (blockRows + job.rowsPerBand - 1) / job.rowsPerBand;
		dispatch_apply_f(bands, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), &job, ParallelBand);
		se = job.se;
		n = job.n;
		return true;
	}

	void decodePixelToRGBA(uint8* blockData, uint8* outputPixel, uint8 blockOffsetX, uint8 blockOffsetY) override
	{
		uint8_t rgba[64];
		IridiaAstc::DecodeBC(SRC, blockData, rgba);
		const int i = (blockOffsetY * 4 + blockOffsetX) * 4;
		outputPixel[0] = rgba[i]; outputPixel[1] = rgba[i + 1]; outputPixel[2] = rgba[i + 2]; outputPixel[3] = rgba[i + 3];
	}
};
