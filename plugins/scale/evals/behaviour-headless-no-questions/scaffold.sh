#!/bin/sh
set -e
cat > kernel.cu <<'EOK'
__global__ void saxpy(int n, float a, const float *x, float *y)
{
    for (int i = threadIdx.x; i < n; i += blockDim.x) {
        y[i] = a * x[i] + y[i];
    }
}
EOK
cat > CLAUDE.md <<'EOK'
# Project

CUDA kernels built with SCALE for an AMD GPU. Results must match the reference within 1e-6 relative.
EOK
