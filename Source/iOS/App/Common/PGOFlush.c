// Iridia PGO flush shim — see PGOFlush.h.
//
// The __llvm_profile_* runtime is linked into the PVlibDolphin dylib ONLY when it is built with
// -fprofile-generate (DOL_PGO=generate). In a normal shipping build those symbols do not exist
// anywhere, so we MUST NOT create a link-time reference to them — a plain extern (even
// __attribute__((weak_import))) still link-errors with "Undefined symbol ___llvm_profile_*",
// because weak_import only relaxes weak-linking against a dylib that actually exports the symbol,
// not against a symbol that is entirely absent (it comes from a static archive when instrumented).
//
// Solution: resolve the symbols at RUNTIME via dlsym(RTLD_DEFAULT, …). No link-time dependency at
// all — the app links cleanly in every configuration. When the loaded image is instrumented, dlsym
// finds the functions; otherwise it returns NULL and every entry point is a safe no-op. This also
// needs zero coordination between the (separate) xcframework build and the app build.

#include "PGOFlush.h"

#include <dlfcn.h>

// dlsym takes the C symbol name WITHOUT the leading underscore the assembler adds, i.e. the name
// exactly as written in C source. The C function __llvm_profile_write_file becomes the Mach-O
// symbol ___llvm_profile_write_file; dlsym("__llvm_profile_write_file") looks it up correctly.
typedef int (*iridia_llvm_write_file_fn)(void);
typedef void (*iridia_llvm_set_filename_fn)(const char*);

void IridiaPGOSetPath(const char* path)
{
  if (!path)
    return;
  iridia_llvm_set_filename_fn set_filename =
      (iridia_llvm_set_filename_fn)dlsym(RTLD_DEFAULT, "gcemu_pgo_set_filename");
  if (set_filename)
    set_filename(path);
}

int IridiaPGOFlush(void)
{
  iridia_llvm_write_file_fn write_file =
      (iridia_llvm_write_file_fn)dlsym(RTLD_DEFAULT, "gcemu_pgo_write_file");
  if (!write_file)
    return -1;  // not an instrumented build
  return write_file();
}

int IridiaPGOAvailable(void)
{
  // gc-emu: the runtime's own symbols are hidden; the core exports these wrappers in instrumented
  // builds only (Source/Core/Common/PGOExports.cpp).
  return dlsym(RTLD_DEFAULT, "gcemu_pgo_write_file") != 0;
}
