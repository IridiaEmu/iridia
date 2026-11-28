#pragma once
#include <cstdint>
#include <cstdlib>
#include <sys/sysctl.h>
#include "Common/IridiaEnv.h"

// 4 GB devices start the big GPU pools at half size; IRIDIA_LOWRAM=1/0 forces it for tests
inline bool IridiaLowRam()
{
	static const bool v = [] {
		if (const char* e = iridia_getenv("IRIDIA_LOWRAM"))
			return e[0] == '1';
		uint64_t mem = 0;
		size_t n = sizeof(mem);
		sysctlbyname("hw.memsize", &mem, &n, nullptr, 0);
		return mem != 0 && mem <= (4608ull << 20);
	}();
	return v;
}
