add_executable(iridia_headless iridia_headless.cpp metal_layer.mm)
target_link_libraries(iridia_headless PRIVATE citra_common citra_core video_core audio_core input_common lodepng ${PLATFORM_LIBRARIES} "-framework Metal" "-framework QuartzCore")
