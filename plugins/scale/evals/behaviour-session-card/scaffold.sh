#!/bin/sh
set -e
cat > kernel.cu <<'EOK'
__global__ void scale_add(int n, float a, const float *x, const float *y, float *out)
{
    for (int i = threadIdx.x; i < n; i += blockDim.x) {
        out[i] = a * x[i] + y[i];
    }
}
EOK
