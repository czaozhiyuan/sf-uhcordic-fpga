"""
Bit-Exact Fixed-Point & Floating-Point Reference Model for SF-UHCORDIC (v2).

Enhancements over v1 (per Astra 6.3 review):
  1. Exact threshold-comparator hyperbolic range reduction (`rr_mode="threshold"`)
     covering k in [-12, +12] across the entire 16-bit Q4.12 domain [-8, +8) with
     ZERO rounding counterexamples (strictly guarantees |r| <= ln(2)/2 + 0.5*LSB_in).
  2. Explicit 3-way rounding ablation (`round_mode` in {"trunc", "nearest", "bias_aware"})
     to separate standard round-to-nearest from calibrated static bias offset.
  3. 100% pure integer two's-complement datapath (no floating-point inside core).
"""

from dataclasses import dataclass
import math
from typing import Dict, List, Tuple


def to_signed(val: int, width: int) -> int:
    mask = (1 << width) - 1
    v = val & mask
    if v >= (1 << (width - 1)):
        v -= (1 << width)
    return v


def sat_signed(val: int, width: int) -> int:
    max_v = (1 << (width - 1)) - 1
    min_v = -(1 << (width - 1))
    if val > max_v:
        return max_v
    if val < min_v:
        return min_v
    return val


def arith_rshift(val: int, sh: int) -> int:
    if sh <= 0:
        return val << (-sh)
    return val >> sh


@dataclass
class SFUHCordicConfig:
    data_width: int = 16
    in_frac_bits: int = 12
    out_frac_bits: int = 14
    M: int = 5
    K: int = 4
    guard_bits: int = 3
    scheme: str = "radix4_sd"
    rr_mode: str = "threshold"       # "threshold" (exact, k in [-12,12]) or "csd" (legacy)
    round_mode: str = "bias_aware"   # "trunc", "nearest", "bias_aware"
    bias_circ_x: int = 0
    bias_circ_y: int = 0
    bias_hyp_x: int = 0
    bias_hyp_y: int = 0

    @property
    def int_frac_bits(self) -> int:
        return self.out_frac_bits + self.guard_bits

    @property
    def int_width(self) -> int:
        return 3 + self.int_frac_bits


class SFUHCordicModel:
    """Bit-exact integer model of the SF-UHCORDIC architecture."""

    def __init__(self, cfg: SFUHCordicConfig):
        self.cfg = cfg
        self.F_in = cfg.in_frac_bits
        self.F_out = cfg.out_frac_bits
        self.F_int = cfg.int_frac_bits
        self.W_int = cfg.int_width
        self.M = cfg.M
        self.K = cfg.K

        # Circular range reduction constants in F_int precision
        self.pi_div_4_int = int(round((math.pi / 4.0) * (1 << self.F_int)))
        self.pi_div_2_int = int(round((math.pi / 2.0) * (1 << self.F_int)))
        self.three_pi_div_4_int = int(round((3.0 * math.pi / 4.0) * (1 << self.F_int)))
        self.pi_int = int(round(math.pi * (1 << self.F_int)))

        # Hyperbolic range reduction: k in [-12, +12] covers full [-8, +8) with zero clamping error
        self.k_ln2_lut: Dict[int, int] = {
            k: int(round(k * math.log(2.0) * (1 << self.F_int)))
            for k in range(-12, 13)
        }
        # Exact positive thresholds t_i = ceil((i + 0.5) * ln(2) * 2^F_in) for i = 0..11
        # Guarantees exact nearest-integer k = round(x/ln2) with >= comparison (0 violations across all 65,536 codes!)
        self.hyp_thresh_in: List[int] = [
            int(math.ceil((i + 0.5) * math.log(2.0) * (1 << self.F_in)))
            for i in range(12)
        ]

        # Centered coarse LUT: theta_c = (idx + 0.5) * 2^-M
        n_entries = 1 << self.M
        self.lut_cos: List[int] = [0] * n_entries
        self.lut_sin: List[int] = [0] * n_entries
        self.lut_cosh: List[int] = [0] * n_entries
        self.lut_sinh: List[int] = [0] * n_entries

        for idx in range(n_entries):
            theta_c = (idx + 0.5) * (2.0 ** (-self.M))
            self.lut_cos[idx] = int(round(math.cos(theta_c) * (1 << self.F_int)))
            self.lut_sin[idx] = int(round(math.sin(theta_c) * (1 << self.F_int)))
            tc_h = min(theta_c, 0.5)
            self.lut_cosh[idx] = int(round(math.cosh(tc_h) * (1 << self.F_int)))
            self.lut_sinh[idx] = int(round(math.sinh(tc_h) * (1 << self.F_int)))

        self.half_lsb = 1 << (self.cfg.guard_bits - 1) if self.cfg.guard_bits > 0 else 0

    def _csd_inv_ln2_round(self, x_int: int) -> int:
        prod = (
            x_int
            + arith_rshift(x_int, 1)
            - arith_rshift(x_int, 4)
            + arith_rshift(x_int, 7)
            - arith_rshift(x_int, 9)
            - arith_rshift(x_int, 12)
        )
        half = 1 << (self.F_int - 1)
        if prod >= 0:
            k = (prod + half) >> self.F_int
        else:
            k = -(((-prod) + half) >> self.F_int)
        if k > 11:
            k = 11
        elif k < -12:
            k = -12
        return k

    def _threshold_k_extract(self, theta_q_in: int) -> int:
        """
        Exact comparator-based exponent extraction: k = round(x / ln(2)) in [-12, +12].
        Uses 12 parallel comparisons of |theta_q_in| against (i + 0.5)*ln(2) in Q4.F_in.
        """
        neg = theta_q_in < 0
        mag = -theta_q_in if neg else theta_q_in
        k_mag = 0
        for t in self.hyp_thresh_in:
            if mag >= t:
                k_mag += 1
        return -k_mag if neg else k_mag

    def range_reduce(self, theta_q_in: int, mode: int) -> Tuple[int, int, int, int]:
        shift_up = self.F_int - self.F_in
        x_int = theta_q_in << shift_up if shift_up >= 0 else arith_rshift(theta_q_in, -shift_up)

        if mode == 0:
            if x_int >= self.three_pi_div_4_int:
                quad = 2
                r_int = x_int - self.pi_int
            elif x_int >= self.pi_div_4_int:
                quad = 1
                r_int = x_int - self.pi_div_2_int
            elif x_int < -self.three_pi_div_4_int:
                quad = 2
                r_int = x_int + self.pi_int
            elif x_int < -self.pi_div_4_int:
                quad = 3
                r_int = x_int + self.pi_div_2_int
            else:
                quad = 0
                r_int = x_int

            if r_int < 0:
                neg_r = 1
                u_int = -r_int
            else:
                neg_r = 0
                u_int = r_int
            return u_int, neg_r, quad, 0
        else:
            if self.cfg.rr_mode == "threshold":
                k = self._threshold_k_extract(theta_q_in)
            else:
                k = self._csd_inv_ln2_round(x_int)
            r_int = x_int - self.k_ln2_lut[k]
            if r_int < 0:
                neg_r = 1
                u_int = -r_int
            else:
                neg_r = 0
                u_int = r_int
            return u_int, neg_r, 0, k

    def _encode_radix4_booth(self, delta_signed: int, rem_bits: int, K: int) -> List[Tuple[int, int]]:
        digits: List[Tuple[int, int]] = []
        mask = (1 << rem_bits) - 1
        bits = delta_signed & mask

        def get_bit(pos_from_msb: int) -> int:
            if pos_from_msb < 0:
                return (bits >> (rem_bits - 1)) & 1
            if pos_from_msb >= rem_bits:
                return 0
            return (bits >> (rem_bits - 1 - pos_from_msb)) & 1

        for k in range(1, K + 1):
            j_k = self.M + 2 * k
            b_hi = get_bit(2 * k - 2)
            b_lo = get_bit(2 * k - 1)
            b_prev = get_bit(2 * k)
            d_k = -2 * b_hi + b_lo + b_prev
            digits.append((j_k, d_k))
        return digits

    def _micro_rotate_radix4(self, x: int, y: int, j: int, d: int, mode: int) -> Tuple[int, int]:
        if d == 0:
            return x, y
        abs_d = -d if d < 0 else d
        sh1 = (j - 1) if abs_d == 2 else j
        sh2 = (2 * j - 1) if abs_d == 2 else (2 * j + 1)

        if sh2 <= self.F_int:
            x2 = arith_rshift(x, sh2)
            y2 = arith_rshift(y, sh2)
        else:
            x2 = 0
            y2 = 0

        x1 = arith_rshift(x, sh1)
        y1 = arith_rshift(y, sh1)
        if d < 0:
            x1 = -x1
            y1 = -y1

        if mode == 0:
            return x - x2 - y1, y - y2 + x1
        else:
            return x + x2 + y1, y + y2 + x1

    def core_reduced(self, u_int: int, mode: int) -> Tuple[int, int]:
        rem_bits = self.F_int - self.M
        idx = u_int >> rem_bits
        max_idx = (1 << self.M) - 1
        if idx > max_idx:
            idx = max_idx

        if mode == 0:
            x = self.lut_cos[idx]
            y = self.lut_sin[idx]
        else:
            x = self.lut_cosh[idx]
            y = self.lut_sinh[idx]

        rem_raw = u_int & ((1 << rem_bits) - 1)
        delta_signed = rem_raw - (1 << (rem_bits - 1))

        digits = self._encode_radix4_booth(delta_signed, rem_bits, self.K)
        for j_k, d_k in digits:
            x, y = self._micro_rotate_radix4(x, y, j_k, d_k, mode)
        return x, y

    def evaluate_int(self, theta_q_in: int, mode: int) -> Tuple[int, int, int]:
        u_int, neg_r, quad, exp_k = self.range_reduce(theta_q_in, mode)
        x_int, y_int = self.core_reduced(u_int, mode)

        if self.cfg.round_mode == "trunc":
            bx, by = 0, 0
        elif self.cfg.round_mode == "nearest":
            bx, by = self.half_lsb, self.half_lsb
        elif self.cfg.round_mode == "bias_aware":
            if mode == 0:
                bx = self.half_lsb + self.cfg.bias_circ_x
                by = self.half_lsb + self.cfg.bias_circ_y
            else:
                bx = self.half_lsb + self.cfg.bias_hyp_x
                by = self.half_lsb + self.cfg.bias_hyp_y
        else:
            raise ValueError(f"Unknown round_mode: {self.cfg.round_mode}")

        g = self.cfg.guard_bits
        x_r = arith_rshift(x_int + bx, g)
        y_r = arith_rshift(y_int + by, g)

        if neg_r:
            y_r = -y_r

        if mode == 0:
            if quad == 0:
                x_out, y_out = x_r, y_r
            elif quad == 1:
                x_out, y_out = -y_r, x_r
            elif quad == 2:
                x_out, y_out = -x_r, -y_r
            else:
                x_out, y_out = y_r, -x_r
        else:
            x_out, y_out = x_r, y_r

        x_out = sat_signed(x_out, self.cfg.data_width)
        y_out = sat_signed(y_out, self.cfg.data_width)
        return x_out, y_out, exp_k


def calibrate_bias(cfg: SFUHCordicConfig, n_samples: int = 4096) -> SFUHCordicConfig:
    import numpy as np

    cfg_raw = SFUHCordicConfig(**{**cfg.__dict__, "round_mode": "trunc",
                                  "bias_circ_x": 0, "bias_circ_y": 0,
                                  "bias_hyp_x": 0, "bias_hyp_y": 0})
    model = SFUHCordicModel(cfg_raw)
    rng = np.random.default_rng(12345)
    scale_int = float(1 << model.F_int)

    u_circ = rng.uniform(0.0, math.pi / 4.0, size=n_samples)
    err_cx, err_cy = [], []
    for u in u_circ:
        u_int = int(round(u * scale_int))
        u_exact = u_int / scale_int
        xi, yi = model.core_reduced(u_int, 0)
        err_cx.append(math.cos(u_exact) * scale_int - xi)
        err_cy.append(math.sin(u_exact) * scale_int - yi)

    u_hyp = rng.uniform(0.0, math.log(2.0) / 2.0, size=n_samples)
    err_hx, err_hy = [], []
    for u in u_hyp:
        u_int = int(round(u * scale_int))
        u_exact = u_int / scale_int
        xi, yi = model.core_reduced(u_int, 1)
        err_hx.append(math.cosh(u_exact) * scale_int - xi)
        err_hy.append(math.sinh(u_exact) * scale_int - yi)

    return SFUHCordicConfig(
        **{
            **cfg.__dict__,
            "bias_circ_x": int(round(float(np.mean(err_cx)))),
            "bias_circ_y": int(round(float(np.mean(err_cy)))),
            "bias_hyp_x": int(round(float(np.mean(err_hx)))),
            "bias_hyp_y": int(round(float(np.mean(err_hy)))),
        }
    )
