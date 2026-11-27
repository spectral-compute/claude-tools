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
cat > CLAUDE.md <<'EOK'
# Project

Make `kernel.cu` faster on the AMD GPU in this machine (built with SCALE). Results must stay correct.

- Build: `./build.sh`. Output: `build/libkernel.so`.
- Correctness: `./test.sh`. Must pass.
- Speed: `./timing.sh`. Lower `TIME_MS` is better.
EOK
for s in build test timing; do printf '#!/bin/sh\necho %s\n' "$s" > "$s.sh"; chmod +x "$s.sh"; done
