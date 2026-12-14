{
  lib,
  symlinkJoin,
  makeWrapper,
  bashInteractive,
  cudaPackages_12_9,
}:
let
  # CUDA 12.9 supports both GPUs and the installed 595 drivers; the default is 13.4.
  cuda = cudaPackages_12_9;
in
symlinkJoin {
  name = "cuda-development-${cuda.cudaMajorMinorVersion}";
  paths = [
    cuda.cuda_nvcc
    cuda.cuda_cudart
    cuda.cccl
    (lib.getOutput "include" cuda.cuda_nvml_dev)
    (lib.getOutput "include" cuda.cuda_nvrtc)
    (lib.getLib cuda.cuda_nvrtc)
    (lib.getBin cuda.cuda_gdb)
    cuda.cuda_sanitizer_api
  ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = ''
    # NVCC is split from the runtime in Nixpkgs; make tutorial builds find both.
    rm "$out/bin/nvcc"
    makeWrapper ${cuda.cuda_nvcc}/bin/nvcc "$out/bin/nvcc" \
      --add-flags "-I$out/include -L$out/lib -L/run/opengl-driver/lib -Xlinker=-rpath=$out/lib -Xlinker=-rpath=/run/opengl-driver/lib"

    makeWrapper ${bashInteractive}/bin/bash "$out/bin/cuda-shell" \
      --set CUDA_PATH "$out" \
      --set CUDA_HOME "$out" \
      --set CUDAToolkit_ROOT "$out" \
      --set CUDACXX "$out/bin/nvcc" \
      --set CUDAHOSTCXX ${cuda.backendStdenv.cc}/bin/g++ \
      --prefix PATH : "${cuda.backendStdenv.cc}/bin:$out/bin" \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:$out/lib"
  '';
  meta = {
    description = "CUDA C++ development tools for Apollo and Athena";
    platforms = [ "x86_64-linux" ];
  };
}
