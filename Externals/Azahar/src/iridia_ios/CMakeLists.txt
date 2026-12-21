add_library(iridia_ios STATIC CtrBridge.h CtrBridge.mm)
target_link_libraries(iridia_ios PRIVATE citra_common citra_core video_core audio_core input_common)
target_compile_options(iridia_ios PRIVATE -fobjc-arc)
set_source_files_properties(CtrBridge.mm PROPERTIES SKIP_PRECOMPILE_HEADERS ON)
