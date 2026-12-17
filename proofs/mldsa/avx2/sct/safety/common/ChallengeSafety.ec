(* Facts on the challenge shared by the ML-DSA safety proofs.

   The bounds of the products by the challenge (polynomial____challenge_positions,
   polynomial____sparse_multiply_16/32) depend on the number of non-zero
   coefficients of the challenge, exactly tau: these lemmas state that count
   (cnz) and how the sampler and the scans of the challenge change it. *)
require import AllCore List IntDiv.
from Jasmin require import JModel_x86.
require import JWordExtra.
require JArrayExtra.
from JazzEC require import BArray1024.

(* the number of non-zero coefficients of a polynomial of 256 u32 *)
op cnz (c : BArray1024.t) : int = size (ipos (fun k => BArray1024.get32 c k <> W32.zero) 256).

(* the 32-bit loads of the byte array (get256d_bits32, get32_zero) *)
clone export JArrayExtra.BAE as BArray1024E with theory A <- BArray1024.

(* the non-zero coefficients are the positive ones and the negative ones *)
lemma cnz_sign (c : BArray1024.t) :
  cnz c = size (ipos (fun k => 0 < W32.to_sint (BArray1024.get32 c k)) 256)
        + size (ipos (fun k => W32.to_sint (BArray1024.get32 c k) < 0) 256).
proof.
rewrite /cnz (size_ipos_or (fun k => 0 < W32.to_sint (BArray1024.get32 c k))
  (fun k => W32.to_sint (BArray1024.get32 c k) < 0)) //.
+ by move=> k /=; apply nz_sint.
by move=> k /=; smt().
qed.

lemma shl1E (x : int) : x `<<` 1 = x * 2.
proof. by rewrite /JUtils.(`<<`). qed.

lemma shl2E (x : int) : x `<<` 2 = x * 4.
proof. by rewrite /JUtils.(`<<`). qed.
