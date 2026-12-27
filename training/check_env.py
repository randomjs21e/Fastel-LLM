import sys

import torch

print("python", sys.version.split()[0])
print("torch", torch.__version__)
print("cuda_available", torch.cuda.is_available())
if torch.cuda.is_available():
    print("gpu", torch.cuda.get_device_name(0))
    print("vram_gb", round(torch.cuda.get_device_properties(0).total_memory / 1e9, 1))

try:
    import unsloth

    print("unsloth", getattr(unsloth, "__version__", "installed"))
except Exception as exc:  # noqa: BLE001
    print("unsloth_error", repr(exc))

try:
    import bitsandbytes

    print("bitsandbytes", bitsandbytes.__version__)
except Exception as exc:  # noqa: BLE001
    print("bitsandbytes_error", repr(exc))
