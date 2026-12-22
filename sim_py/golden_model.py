"""
Bit-Exact Fixed-Point & Floating-Point Reference Model for SF-UHCORDIC.

All fixed-point computations in the core strictly use Python arbitrary-precision
integers with explicit two's-complement arithmetic right shift (>>), masking,
and truncation—no floating-point operations or math.floor inside the datapath.
"""

from dataclasses import dataclass
import math
from typing import Dict, List, Tuple


def to_signed(val: int, width: int) -> int:
    """Wrap integer to signed two's-complement representation of `width` bits."""
    mask = (1 << width) - 1
    v = val & mask
    if v >= (1 << (width - 1)):
        v -= (1 << width)
    return v


def sat_signed(val: int, width: int) -> int:
    """Saturate integer to signed `width`-bit two's-complement range."""
    max_v = (1 << (width - 1)) - 1
    min_v = -(1 << (width - 1))
    if val > max_v:
        return max_v
    if val < min_v:
        return min_v
    return val


def arith_rshift(val: int, sh: int) -> int:
    """Two's-complement arithmetic right shift (matches Verilog signed >>>)."""
    if sh <= 0:
        return val << (-sh)
    return val >> sh


@dataclass
class SFUHCordicConfig:
    data_width: int = 16       # Input/Output word length W (16 or 24)
    in_frac_bits: int = 12     # Input format Q4.(W-4), covers [-8, 8) exactly
    out_frac_bits: int = 14    # Output format Q2.(W-2) for cos/sin and hyp mantissa
    M: int = 5                 # Coarse LUT index bits (u in [0, pi/4) -> 2^M bins)
    K: int = 4                 # Number of micro-rotation stages
    guard_bits: int = 3        # Internal extra fractional guard bits
    scheme: str = "radix4_sd"  # "radix4_sd" or "radix2_tail"
    bias_comp: bool = True     # Error-bias-aware rounding in reduced domain
    # Learned static bias constants (in internal LSB units) per (mode, channel)
    bias_circ_x: int = 0
    bias_circ_y: int = 0
    bias_hyp_x: int = 0
    bias_hyp_y: int = 0

    @property
    def int_frac_bits(self) -> int:
        return self.out_frac_bits + self.guard_bits

    @property
    def int_width(self) -> int:
        # Q3.(out_frac_bits + guard_bits): signed 3 integer bits covers [-4, 4)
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

        # Precompute fixed-point constants (synthesized as constants/ROM in RTL)
        # Range reduction constants in Q4.F_int precision
        self.pi_div_4_int = int(round((math.pi / 4.0) * (1 << self.F_int)))
        self.pi_div_2_int = int(round((math.pi / 2.0) * (1 << self.F_int)))
        self.three_pi_div_4_int = int(round((3.0 * math.pi / 4.0) * (1 << self.F_int)))
        self.pi_int = int(round(math.pi * (1 << self.F_int)))

        # Hyperbolic range reduction: k in [-12, +11] covers full Q4.F_in range [-8, +8)
        self.k_ln2_lut: Dict[int, int] = {
            k: int(round(k * math.log(2.0) * (1 << self.F_int)))
            for k in range(-12, 12)
        }

        # Coarse LUT: indexed by idx in [0, 2^M - 1], centered at (idx + 0.5) * 2^-M
        # Circular uses u in [0, pi/4], Hyperbolic uses u in [0, ln(2)/2]
        n_entries = 1 << self.M
        self.lut_cos: List[int] = [0] * n_entries
        self.lut_sin: List[int] = [0] * n_entries
        self.lut_cosh: List[int] = [0] * n_entries
        self.lut_sinh: List[int] = [0] * n_entries

        for idx in range(n_entries):
            theta_c = (idx + 0.5) * (2.0 ** (-self.M))
            self.lut_cos[idx] = int(round(math.cos(theta_c) * (1 << self.F_int)))
            self.lut_sin[idx] = int(round(math.sin(theta_c) * (1 << self.F_int)))
            # Clamp hyperbolic table entries to valid reduced domain u <= 0.5
            tc_h = min(theta_c, 0.5)
            self.lut_cosh[idx] = int(round(math.cosh(tc_h) * (1 << self.F_int)))
            self.lut_sinh[idx] = int(round(math.sinh(tc_h) * (1 << self.F_int)))

        # Default rounding half-LSB bias
        self.half_lsb = 1 << (self.cfg.guard_bits - 1) if self.cfg.guard_bits > 0 else 0

    def _csd_inv_ln2_round(self, x_int: int) -> int:
        """
        Compute k = round(x / ln(2)) using multiplierless CSD shift-add.
        x_int is in Q4.F_int.
        1 / ln(2) = 1.4426950408889634
        CSD approx: 1 + 2^-1 - 2^-4 + 2^-7 - 2^-9 - 2^-12 = 1.442626953125
        """
        prod = (
            x_int
            + arith_rshift(x_int, 1)
            - arith_rshift(x_int, 4)
            + arith_rshift(x_int, 7)
            - arith_rshift(x_int, 9)
            - arith_rshift(x_int, 12)
        )
        # Round to nearest integer from F_int fractional bits
        half = 1 << (self.F_int - 1)
        if prod >= 0:
            k = (prod + half) >> self.F_int
        else:
            k = -(((-prod) + half) >> self.F_int)
        # Clamp k to [-12, 11] (signed 5-bit, covers [-8, +8) for Softmax)
        if k > 11:
            k = 11
        elif k < -12:
            k = -12
        return k

    def range_reduce(self, theta_q_in: int, mode: int) -> Tuple[int, int, int, int]:
        """
        Multiplierless range reduction.
        Input:
            theta_q_in: signed integer in Q4.F_in
            mode: 0 = circular [-pi, pi], 1 = hyperbolic [-4, 4]
        Returns:
            u_int: unsigned non-negative reduced angle in F_int fractional bits, u < 0.8
            neg_r: 1 if original reduced residual r < 0 else 0
            quad:  circular quadrant in {0, 1, 2, 3} (0 for hyperbolic)
            exp_k: hyperbolic shift exponent k in [-6, 6] (0 for circular)
        """
        # Align input to F_int fractional bits
        shift_up = self.F_int - self.F_in
        x_int = theta_q_in << shift_up if shift_up >= 0 else arith_rshift(theta_q_in, -shift_up)

        if mode == 0:
            # Circular mode: threshold comparison against +-pi/4, +-3pi/4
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
            # Hyperbolic mode: k = round(x / ln(2)), r = x - k * ln(2)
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
        """
        Recode signed residual `delta_signed` (representing delta * 2^F_int,
        width = rem_bits = F_int - M, value in [-2^(rem_bits-1), 2^(rem_bits-1) - 1])
        into K Radix-4 Booth digits d_k in {-2, -1, 0, +1, +2} at bit weights 2^(-j_k).
        """
        # We pad the residual at LSB if needed so we can extract 2*K bits cleanly.
        # Top bit of delta_signed has weight 2^-(M+1), i.e., bit index (rem_bits - 1).
        # Group k (1-indexed, k=1..K) covers two bits with weight j_k = M + 2*k:
        #   MSB of group has weight 2^-(M + 2*k - 1)
        #   LSB of group has weight 2^-(M + 2*k)
        #   Previous bit (overlap) has weight 2^-(M + 2*k + 1)
        digits: List[Tuple[int, int]] = []
        # Work with two's complement bit vector of width rem_bits
        mask = (1 << rem_bits) - 1
        bits = delta_signed & mask

        def get_bit(pos_from_msb: int) -> int:
            # pos_from_msb = 0 is the sign bit (weight -2^-(M+1))
            if pos_from_msb < 0:
                return (bits >> (rem_bits - 1)) & 1
            if pos_from_msb >= rem_bits:
                return 0
            return (bits >> (rem_bits - 1 - pos_from_msb)) & 1

        for k in range(1, K + 1):
            j_k = self.M + 2 * k
            # Standard Radix-4 Booth triplet (b_{2k-2}, b_{2k-1}, b_{2k})
            # where b_0 is MSB (weight -2^-(M+1)), b_1 has weight +2^-(M+2), etc.
            b_hi = get_bit(2 * k - 2)
            b_lo = get_bit(2 * k - 1)
            b_prev = get_bit(2 * k)
            # Booth value: -2*b_hi + b_lo + b_prev
            d_k = -2 * b_hi + b_lo + b_prev
            digits.append((j_k, d_k))
        return digits

    def _micro_rotate_radix4(self, x: int, y: int, j: int, d: int, mode: int) -> Tuple[int, int]:
        """
        Single Radix-4 scaling-free 2nd-order Taylor micro-rotation.
        angle alpha = d * 2^-j, d in {-2, -1, 0, +1, +2}.
        mode=0 (circular, mu=+1):
            x' = x - (alpha^2/2)*x - alpha*y
            y' = y - (alpha^2/2)*y + alpha*x
        mode=1 (hyperbolic, mu=-1):
            x' = x + (alpha^2/2)*x + alpha*y
            y' = y + (alpha^2/2)*y + alpha*x
        """
        if d == 0:
            return x, y

        abs_d = -d if d < 0 else d
        # First-order shift: |alpha| = 2^-sh1
        sh1 = (j - 1) if abs_d == 2 else j
        # Second-order shift: alpha^2/2 = 2^-sh2
        sh2 = (2 * j - 1) if abs_d == 2 else (2 * j + 1)

        # Automatic 2nd-order term pruning when shift exceeds internal fractional width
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
            # Circular: mu = +1
            x_next = x - x2 - y1
            y_next = y - y2 + x1
        else:
            # Hyperbolic: mu = -1
            x_next = x + x2 + y1
            y_next = y + y2 + x1

        return x_next, y_next

    def _micro_rotate_radix2(self, x: int, y: int, j: int, d: int, mode: int) -> Tuple[int, int]:
        """Single Radix-2 scaling-free 2nd-order Taylor micro-rotation, d in {-1, 0, +1}."""
        if d == 0:
            return x, y
        sh1 = j
        sh2 = 2 * j + 1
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
        """
        Execute SF-UHCORDIC core on non-negative reduced angle u_int (F_int frac bits).
        Returns (x_int, y_int) in Q3.F_int BEFORE rounding and quadrant/sign recovery.
        """
        rem_bits = self.F_int - self.M
        idx = u_int >> rem_bits
        # Clamp idx safely
        max_idx = (1 << self.M) - 1
        if idx > max_idx:
            idx = max_idx

        # Stage 0: Coarse LUT lookup
        if mode == 0:
            x = self.lut_cos[idx]
            y = self.lut_sin[idx]
        else:
            x = self.lut_cosh[idx]
            y = self.lut_sinh[idx]

        # Centered signed residual: delta = u - (idx + 0.5)*2^-M
        # In two's complement, simply flip MSB of rem_bits!
        rem_raw = u_int & ((1 << rem_bits) - 1)
        delta_signed = rem_raw - (1 << (rem_bits - 1))

        if self.cfg.scheme == "radix4_sd":
            digits = self._encode_radix4_booth(delta_signed, rem_bits, self.K)
            for j_k, d_k in digits:
                x, y = self._micro_rotate_radix4(x, y, j_k, d_k, mode)
        elif self.cfg.scheme == "radix2_tail":
            # First (K-1) stages: Radix-2 2nd-order micro-rotations on top bits of delta
            # Remaining bits: multiplierless shift-add linear tail in stage K
            # Using signed-digit extraction from MSB of delta_signed
            rem = delta_signed
            for s in range(1, self.K):
                j = self.M + s
                # Weight of 2^-j in F_int units is 2^(F_int - j)
                w_step = 1 << (self.F_int - j)
                half_w = w_step >> 1
                if rem >= half_w:
                    d = 1
                    rem -= w_step
                elif rem < -half_w:
                    d = -1
                    rem += w_step
                else:
                    d = 0
                x, y = self._micro_rotate_radix2(x, y, j, d, mode)

            # Final stage K: multiplierless shift-add linear tail for remaining bits
            # Process up to 6 remaining bits (exact shift-add sum of 1st-order terms)
            j_start = self.M + self.K
            j_end = min(self.F_int, j_start + 6)
            dx = 0
            dy = 0
            for j in range(j_start, j_end + 1):
                w_step = 1 << (self.F_int - j)
                half_w = w_step >> 1
                if rem >= half_w:
                    d = 1
                    rem -= w_step
                elif rem < -half_w:
                    d = -1
                    rem += w_step
                else:
                    d = 0
                if d != 0:
                    x1 = arith_rshift(x, j)
                    y1 = arith_rshift(y, j)
                    if d < 0:
                        x1 = -x1
                        y1 = -y1
                    if mode == 0:
                        dx -= y1
                        dy += x1
                    else:
                        dx += y1
                        dy += x1
            x = x + dx
            y = y + dy
        else:
            raise ValueError(f"Unknown scheme: {self.cfg.scheme}")

        return x, y

    def evaluate_int(self, theta_q_in: int, mode: int) -> Tuple[int, int, int]:
        """
        Full bit-exact integer evaluation.
        Inputs:
            theta_q_in: signed W-bit integer in Q4.F_in
            mode: 0 = circular, 1 = hyperbolic
        Returns:
            (x_out, y_out, exp_k)
            - mode=0: x_out = cos(theta), y_out = sin(theta) in Q2.F_out, exp_k = 0
            - mode=1: x_out = cosh(r), y_out = sinh(r) in Q2.F_out, exp_k = k in [-6, 6]
                      where exp(x) = 2^k * (x_out + y_out)
                            cosh(x) = 0.5 * (2^k*(x_out+y_out) + 2^-k*(x_out-y_out))
                            sinh(x) = 0.5 * (2^k*(x_out+y_out) - 2^-k*(x_out-y_out))
        """
        u_int, neg_r, quad, exp_k = self.range_reduce(theta_q_in, mode)
        x_int, y_int = self.core_reduced(u_int, mode)

        # Error-bias-aware rounding in reduced domain BEFORE sign/quadrant recovery
        if self.cfg.bias_comp:
            if mode == 0:
                bx = self.half_lsb + self.cfg.bias_circ_x
                by = self.half_lsb + self.cfg.bias_circ_y
            else:
                bx = self.half_lsb + self.cfg.bias_hyp_x
                by = self.half_lsb + self.cfg.bias_hyp_y
        else:
            bx = 0
            by = 0

        g = self.cfg.guard_bits
        x_r = arith_rshift(x_int + bx, g)
        y_r = arith_rshift(y_int + by, g)

        # Apply odd symmetry for y if original reduced residual r < 0
        if neg_r:
            y_r = -y_r

        # Circular quadrant reconstruction
        if mode == 0:
            if quad == 0:
                x_out, y_out = x_r, y_r
            elif quad == 1:
                # theta = r + pi/2: cos(theta) = -sin(r), sin(theta) = cos(r)
                x_out, y_out = -y_r, x_r
            elif quad == 2:
                # theta = r +- pi: cos(theta) = -cos(r), sin(theta) = -sin(r)
                x_out, y_out = -x_r, -y_r
            else:  # quad == 3
                # theta = r - pi/2: cos(theta) = sin(r), sin(theta) = -cos(r)
                x_out, y_out = y_r, -x_r
        else:
            x_out, y_out = x_r, y_r

        x_out = sat_signed(x_out, self.cfg.data_width)
        y_out = sat_signed(y_out, self.cfg.data_width)
        return x_out, y_out, exp_k

    def evaluate_float_decoded(self, theta_float: float, mode: int) -> Tuple[float, float, float]:
        """
        Helper for Python accuracy evaluation: quantizes theta_float to Q4.F_in,
        runs bit-exact integer model, and decodes output to float for error metrics.
        Returns:
            mode=0: (cos_est, sin_est, 0.0)
            mode=1: (cosh_est, sinh_est, exp_est) reconstructed via exact block-float shift 2^k
        """
        theta_q = sat_signed(int(round(theta_float * (1 << self.F_in))), self.cfg.data_width)
        x_out, y_out, k = self.evaluate_int(theta_q, mode)
        scale = float(1 << self.F_out)
        xf = x_out / scale
        yf = y_out / scale
        if mode == 0:
            return xf, yf, 0.0
        else:
            exp_r = xf + yf
            exp_neg_r = xf - yf
            exp_x = math.ldexp(exp_r, k)
            exp_neg_x = math.ldexp(exp_neg_r, -k)
            cosh_x = 0.5 * (exp_x + exp_neg_x)
            sinh_x = 0.5 * (exp_x - exp_neg_x)
            return cosh_x, sinh_x, exp_x


def calibrate_bias(cfg: SFUHCordicConfig, n_samples: int = 4096) -> SFUHCordicConfig:
    """
    Measure mean reduced-domain truncation error (before rounding) and set
    zero-overhead static bias constants per (mode, channel).
    """
    import numpy as np

    cfg_raw = SFUHCordicConfig(**{**cfg.__dict__, "bias_comp": False,
                                  "bias_circ_x": 0, "bias_circ_y": 0,
                                  "bias_hyp_x": 0, "bias_hyp_y": 0})
    model = SFUHCordicModel(cfg_raw)
    rng = np.random.default_rng(12345)

    scale_int = float(1 << model.F_int)

    # Circular reduced domain u in [0, pi/4]
    u_circ = rng.uniform(0.0, math.pi / 4.0, size=n_samples)
    err_cx, err_cy = [], []
    for u in u_circ:
        u_int = int(round(u * scale_int))
        u_exact = u_int / scale_int
        xi, yi = model.core_reduced(u_int, 0)
        err_cx.append(math.cos(u_exact) * scale_int - xi)
        err_cy.append(math.sin(u_exact) * scale_int - yi)

    # Hyperbolic reduced domain u in [0, ln(2)/2]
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
