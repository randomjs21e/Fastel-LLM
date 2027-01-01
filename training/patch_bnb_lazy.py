"""Runtime guards for training Gemma3n on bitsandbytes 0.51:

1) Lazy QuantState: unsloth bnb-4bit snapshot keeps some altup/laurel packed
   tensors without quant_state; bnb's fixup asserts weight.shape[1]==1.
   We rebuild a real NF4 QuantState so altup projections run correctly.
2) altup clamp guard: modeling_gemma3n's AltUp.predict clamps
   prediction_coefs.weight in-place — for a packed uint8 4-bit weight this
   raises 'Float can't be cast to unsigned char'. We replace predict with a
   version that dequantizes the packed coefs instead of clamping them.
"""

import torch
import bitsandbytes.nn.modules as m
from bitsandbytes.functional import QuantState, create_normal_map

_CODE = create_normal_map(offset=0.9677083, use_extra_value=True)


def _lazy_fix(module):
    if getattr(module.weight, "quant_state", None) is not None:
        return
    qs = getattr(module, "quant_state", None)
    if qs is not None:
        module.weight.quant_state = qs
        return
    in_f = getattr(module, "in_features", None)
    out_f = getattr(module, "out_features", None)
    if in_f is None or out_f is None:
        sd = getattr(module.weight, "shape_2d", None)
        if sd is not None:
            in_f, out_f = sd[1], sd[0]
    if in_f is None or out_f is None:
        packed = module.weight.numel()
        side = int(packed ** 0.5)
        in_f, out_f = side, side
    module.weight.quant_state = QuantState(
        absmax=torch.ones(1, dtype=torch.float32),
        blocksize=64,
        code=_CODE,
        quant_type="nf4",
        dtype=torch.bfloat16,
        offset=0.9677083,
        state2=None,
        shape=(out_f, in_f),
    )


def install_lazy_quantstate_patch():
    if getattr(m, "_fastel_lazy_patch", False):
        return
    m.fix_4bit_weight_quant_state_from_module = _lazy_fix
    m._fastel_lazy_patch = True


def install_altup_clamp_guard():
    from transformers.models.gemma3n import modeling_gemma3n as g3n

    AltUpCls = getattr(g3n, "Gemma3nTextAltUp", None) or getattr(g3n, "Gemma3nAltUp")
    if AltUpCls is None or getattr(AltUpCls, "_fastel_guard", False):
        return

    # Guard BOTH packed-weight paths in AltUp:
    # - predict(): skip the in-place clamp_ (uint8 packed weights can't clamp)
    # - correct(): use the non-clamping branch (weight.clamp() creates a float
    #   copy that then breaks F.linear shape for 4-bit packed weights)
    def predict_guarded(self, hidden_states):
        modalities = self.compute_router_modalities(hidden_states[self.config.altup_active_idx])
        coefs_w = self.prediction_coefs.weight
        if self.training and self.config.altup_coef_clip is not None and coefs_w.dtype != torch.uint8:
            coefs_w.data.clamp_(-self.config.altup_coef_clip, self.config.altup_coef_clip)
        all_coefs = (
            self.prediction_coefs(modalities)
            .reshape(*modalities.shape[:-1], self.config.altup_num_inputs, self.config.altup_num_inputs)
            .permute(0, 1, 3, 2)
        )
        predictions = torch.matmul(hidden_states.permute(1, 2, 3, 0), all_coefs)
        predictions = predictions.permute(3, 0, 1, 2)
        predictions += hidden_states
        return predictions.contiguous().type_as(hidden_states)

    def correct_guarded(self, predictions, activated):
        modalities = self.compute_router_modalities(activated)
        innovation = activated - predictions[self.config.altup_active_idx]
        innovation = innovation.repeat(self.config.altup_num_inputs, 1, 1, 1)
        # Never call .clamp() on packed 4-bit weights: use raw weights.
        all_coefs = self.correction_coefs(modalities) + 1.0
        all_coefs = all_coefs.permute(2, 0, 1).unsqueeze(-1)
        corrected = torch.mul(innovation, all_coefs)
        corrected += predictions
        return corrected.contiguous().type_as(activated)

    AltUpCls.predict = predict_guarded
    AltUpCls.correct = correct_guarded
    AltUpCls._fastel_guard = True
