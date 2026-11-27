# The LLVM runtime libraries in the bootstrap tools; see default.nix.
name:
{
  libcxx = [
    "lib/libc++.so"
    "lib/libc++.so.1"
    "lib/libc++.so.1.0"
    "lib/libc++abi.so"
    "lib/libc++abi.so.1"
    "lib/libc++abi.so.1.0"
  ];
  libunwind = [
    "lib/libunwind.so"
    "lib/libunwind.so.1"
    "lib/libunwind.so.1.0"
    "lib/libunwind.a"
  ];
}
.${name}
