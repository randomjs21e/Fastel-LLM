import inspect

import unsloth

print("FastModel", hasattr(unsloth, "FastModel"))
print("FastLanguageModel", hasattr(unsloth, "FastLanguageModel"))
if hasattr(unsloth, "FastModel"):
    print("FastModel.get_peft_model", inspect.signature(unsloth.FastModel.get_peft_model))
if hasattr(unsloth, "FastLanguageModel"):
    print(
        "FastLanguageModel.get_peft_model",
        inspect.signature(unsloth.FastLanguageModel.get_peft_model),
    )
