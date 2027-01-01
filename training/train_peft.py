#!/usr/bin/env python3
"""Standard PEFT QLoRA loop (no TRL, no Unsloth forward patches).

Proven working on this stack (transformers 5.18, bitsandbytes 0.51, Qwen3-4B).
Note: Gemma3n 4-bit training is NOT stable on this stack (altup/laurel packed
tensors crash in backward); use Qwen3 bases here.
"""
from __future__ import annotations

import argparse
import gc
import re

import torch
from datasets import load_dataset
from peft import LoraConfig, PeftModel, get_peft_model, prepare_model_for_kbit_training
from torch.utils.data import DataLoader
from transformers import (
    AutoConfig,
    AutoModelForCausalLM,
    AutoModelForImageTextToText,
    AutoTokenizer,
    BitsAndBytesConfig,
)

BASE = "unsloth/gemma-3-4b-it"


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default=BASE)
    ap.add_argument("--data", default="data/identity_sft_expanded.jsonl")
    ap.add_argument("--out", default="checkpoints/fastellm-2.3-lora")
    ap.add_argument("--epochs", type=int, default=3)
    ap.add_argument("--lr", type=float, default=2e-4)
    ap.add_argument("--max-seq", type=int, default=1024)
    ap.add_argument("--r", type=int, default=16)
    ap.add_argument("--max-steps", type=int, default=0)
    ap.add_argument("--grad-accum", type=int, default=1)
    ap.add_argument("--batch-size", type=int, default=1)
    ap.add_argument("--lora-dropout", type=float, default=0.0)
    ap.add_argument("--pre-quantized", action="store_true")
    ap.add_argument("--init-adapter", default="")
    return ap.parse_args()


def main() -> None:
    args = parse_args()

    tokenizer = AutoTokenizer.from_pretrained(args.base)
    if tokenizer.pad_token is None:
        tokenizer.pad_token = tokenizer.eos_token
    tokenizer.padding_side = "right"

    config = AutoConfig.from_pretrained(args.base)
    arch = (config.architectures or [""])[0]
    model_cls = (
        AutoModelForCausalLM
        if "ConditionalGeneration" not in arch
        else AutoModelForImageTextToText
    )

    if args.pre_quantized:
        model = model_cls.from_pretrained(
            args.base,
            device_map={"": 0},
            torch_dtype=torch.bfloat16,
        )
    else:
        model = model_cls.from_pretrained(
            args.base,
            quantization_config=BitsAndBytesConfig(
                load_in_4bit=True,
                bnb_4bit_quant_type="nf4",
                bnb_4bit_compute_dtype=torch.bfloat16,
                bnb_4bit_use_double_quant=True,
            ),
            device_map={"": 0},
            torch_dtype=torch.bfloat16,
        )
    quantized = bool(getattr(model, "is_loaded_in_4bit", False)) or bool(
        getattr(model, "is_loaded_in_8bit", False)
    )
    quantized_probe = quantized

    pattern = re.compile(
        r"(q_proj|k_proj|v_proj|o_proj|gate_proj|up_proj|down_proj)$"
    )
    skip_part = ("vision", "visual", "multi_modal_projector", "lm_head")
    target_names: list[str] = []
    for name, module in model.named_modules():
        if not pattern.search(name) or any(p in name for p in skip_part):
            continue
        weight = getattr(module, "weight", None)
        if not quantized_probe:
            target_names.append(name)
        elif weight is not None and type(weight).__name__ == "Params4bit":
            target_names.append(name)

    if quantized:
        model = prepare_model_for_kbit_training(
            model,
            use_gradient_checkpointing=True,
            gradient_checkpointing_kwargs={"use_reentrant": False},
        )
        target_modules = target_names or ["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"]
    else:
        target_modules = [
            "q_proj", "k_proj", "v_proj", "o_proj",
            "gate_proj", "up_proj", "down_proj",
        ]
        model.gradient_checkpointing_enable(
            gradient_checkpointing_kwargs={"use_reentrant": False}
        )
        model.enable_input_require_grads()

    print(
        f"LoRA targets: {len(target_modules)} projections "
        f"({'4-bit' if quantized else 'bf16'})",
        flush=True,
    )

    if args.init_adapter:
        model = PeftModel.from_pretrained(model, args.init_adapter, is_trainable=True)
    else:
        model = get_peft_model(
            model,
            LoraConfig(
                r=args.r,
                lora_alpha=args.r * 2,
                lora_dropout=args.lora_dropout,
                bias="none",
                target_modules=target_modules,
                task_type="CAUSAL_LM",
            ),
        )
    model.print_trainable_parameters()
    model.config.use_cache = False

    dataset = load_dataset("json", data_files=args.data, split="train")
    examples = []
    for row in dataset:
        msgs = row["messages"]
        prompt_text = tokenizer.apply_chat_template(
            msgs[:-1], tokenize=False, add_generation_prompt=True
        )
        full_text = tokenizer.apply_chat_template(
            msgs, tokenize=False, add_generation_prompt=False
        )
        p_ids = tokenizer(prompt_text, add_special_tokens=False)["input_ids"]
        f_ids = tokenizer(full_text, add_special_tokens=False)["input_ids"]
        p_len = 0
        for a, b in zip(p_ids, f_ids):
            if a != b:
                break
            p_len += 1
        if len(f_ids) > args.max_seq:
            f_ids = f_ids[:args.max_seq]
        if p_len >= len(f_ids) - 4:
            continue
        labels = list(f_ids)
        for i in range(min(p_len, len(labels))):
            labels[i] = -100
        examples.append({"input_ids": f_ids, "labels": labels})
    print(f"tokenized {len(examples)} examples (assistant-only loss)", flush=True)

    pad_id = tokenizer.pad_token_id

    def collate(batch: list[dict]) -> dict:
        seqs = [torch.tensor(x["input_ids"], dtype=torch.long) for x in batch]
        input_ids = torch.nn.utils.rnn.pad_sequence(
            seqs, batch_first=True, padding_value=pad_id
        )
        attention = torch.nn.utils.rnn.pad_sequence(
            [torch.ones_like(s) for s in seqs],
            batch_first=True,
            padding_value=0,
        )
        label_seqs = [torch.tensor(x["labels"], dtype=torch.long) for x in batch]
        labels = torch.nn.utils.rnn.pad_sequence(
            label_seqs, batch_first=True, padding_value=-100
        )
        labels[attention == 0] = -100
        device = next(model.parameters()).device
        return {
            "input_ids": input_ids.to(device),
            "attention_mask": attention.to(device),
            "labels": labels.to(device),
        }

    loader = DataLoader(examples, batch_size=max(1, args.batch_size), shuffle=True, collate_fn=collate)
    trainable = [p for p in model.parameters() if p.requires_grad]
    optimizer = torch.optim.AdamW(trainable, lr=args.lr, weight_decay=0.0)

    model.train()
    import time
    t_begin = time.time()
    global_step = 0
    accum = max(1, args.grad_accum)
    probe_every = int(__import__("os").environ.get("FASTEL_TRAIN_PROBE", "0"))
    optimizer.zero_grad(set_to_none=True)
    stop_all = False
    for epoch in range(args.epochs):
        total = 0.0
        step = 0
        for step, batch in enumerate(loader, start=1):
            out = model(**batch, use_cache=False)
            loss = out.loss
            (loss / accum).backward()
            total += float(loss.detach())
            if probe_every and step % probe_every == 0:
                print(
                    f"[probe] epoch {epoch + 1} micro {step}/{len(loader)} "
                    f"seq {batch['input_ids'].shape[1]} loss {float(loss.detach()):.4f} "
                    f"elapsed {time.time() - t_begin:.1f}s",
                    flush=True,
                )
            is_last = (step == len(loader)) or (args.max_steps and global_step + 1 >= args.max_steps)
            if step % accum == 0 or is_last:
                torch.nn.utils.clip_grad_norm_(trainable, 1.0)
                optimizer.step()
                optimizer.zero_grad(set_to_none=True)
                global_step += 1
                if global_step % 10 == 0:
                    dt = time.time() - t_begin
                    print(
                        f"epoch {epoch + 1}/{args.epochs} opt_step {global_step} "
                        f"micro {step}/{len(loader)} loss {float(loss.detach()):.4f} "
                        f"avg {total / step:.4f} elapsed {dt / 60:.1f}m",
                        flush=True,
                    )
            if args.max_steps and global_step >= args.max_steps:
                stop_all = True
                break
        print(
            f"epoch {epoch + 1} mean loss {total / max(1, step):.4f}",
            flush=True,
        )
        model.save_pretrained(args.out)
        tokenizer.save_pretrained(args.out)
        ep_dir = f"{args.out}-ep{epoch + 1}"
        model.save_pretrained(ep_dir)
        tokenizer.save_pretrained(ep_dir)
        print(f"Saved epoch {epoch + 1} LoRA adapter to {args.out} and {ep_dir}", flush=True)
        if stop_all:
            break

    del optimizer, loader
    gc.collect()
    torch.cuda.empty_cache()


if __name__ == "__main__":
    main()
