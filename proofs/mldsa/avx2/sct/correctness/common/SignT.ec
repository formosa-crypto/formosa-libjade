require import AllCore List IntDiv RealExp.
from Jasmin require import JModel_x86 JLeakage.
from Spec require import GFq Rq Parameters MLDSA_W32_Rep Symmetric.
from JazzEC require import Array2 Array32 Array64 Array128 Array256 Array416.
require import XWord4.
require import BitEncoding JWordList.
require Leakage.
require BaseT PreludeT PolynomialT CommonNttT CommonModularT CommonInvertNttT.
require CommonRoundingT RoundingT ErrorPolynomialT RowVectorT ColumnVectorT.
require SignatureT SignNormChecksT MatrixAT MaskT ChallengeT CommitmentT S1T S2T T0T HashingT.

abstract theory SignT.

clone import BaseT.BaseT as B.
import S R MLDSAParams.
clone import PreludeT.PreludeT as PR with theory B <- B.
clone import PolynomialT.PolynomialT as PL with theory B <- B.
clone import CommonNttT.CommonNttT as CN with theory B <- B.
clone import CommonModularT.CommonModularT as CM with theory B <- B.
clone import CommonInvertNttT.CommonInvertNttT as CI with theory B <- B.
clone import CommonRoundingT.CommonRoundingT as CRD with theory B <- B.
clone import RoundingT.RoundingT as RD with theory B <- B.
clone import ErrorPolynomialT.ErrorPolynomialT as EP with theory B <- B.
clone import RowVectorT.RowVectorT as RV with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CM <- CM.
clone import ColumnVectorT.ColumnVectorT as CV with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CI <- CI,
  theory CM <- CM, theory CRD <- CRD, theory RD <- RD.
clone import SignatureT.SignatureT as SG with theory B <- B, theory PR <- PR.
clone import SignNormChecksT.SignNormChecksT as SNC with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CM <- CM,
  theory CI <- CI, theory CRD <- CRD, theory RV <- RV, theory SG <- SG.
clone import MatrixAT.MatrixAT as MA with theory B <- B, theory PR <- PR.
clone import MaskT.MaskT as MK with theory B <- B, theory PR <- PR, theory G1 <- SG.G1.
clone import ChallengeT.ChallengeT as CH with theory B <- B.
clone import CommitmentT.CommitmentT as CMT with theory B <- B, theory PR <- PR.
clone import S1T.S1T as S1E with theory B <- B, theory PR <- PR, theory EP <- EP.
clone import S2T.S2T as S2E with theory B <- B, theory PR <- PR, theory EP <- EP.
clone import T0T.T0T as T0 with theory B <- B, theory PR <- PR.
clone import HashingT.HashingT as HS with theory B <- B.
import CR SP.

import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq.
import Array_ctilde Array_sk_enc Array_sig_enc Array_s1_enc Array_s2_enc Array_t0_enc.
import Array_lpolys Array_kpolys Array_w1vec_enc Array_eta_enc.
import BitChunking.

(* -------------------------------------------------------------------- *)
(* Loop-body machine-arithmetic helper.                                 *)
(*                                                                      *)
(* At the bottom of the rejection-sampling loop, the Jasmin code        *)
(* increments `domain_separator_for_mask` (a W16 counter advancing by   *)
(* lvec per iteration) and tests whether the loop has run kappa_max     *)
(* times via the xor+TEST_32+SETcc chain:                               *)
(*                                                                      *)
(*   kappa_diff        := zeroextu32 dsep `^` of_int ((2^16-1 - lvec) %/ lvec * lvec) *)
(*   kappa_bit         := SETcc (TEST_32 kappa_diff kappa_diff).`5      *)
(*   kappa_exceeded_R  := kappa_exceeded `|` zeroextu64 kappa_bit       *)
(*                                                                      *)
(* This packages the key invariant the smt() at the end of the loop    *)
(* body needs: that `kappa_exceeded_R` tracks `kappa_max <= kappa+1`    *)
(* exactly, assuming the prior iteration's `kappa_exceeded` tracked    *)
(* `kappa_max <= kappa`, and the counter has advanced by `lvec`.        *)
(* -------------------------------------------------------------------- *)

lemma kappa_bit_update (kappa : int) (kappa_e : W64.t) (dsep : W16.t) :
  0 <= kappa =>
  kappa_max = (65535 - lvec) %/ lvec =>
  W16.to_uint dsep = (kappa + 1) * lvec =>
  (kappa_e = W64.one) = (kappa_max <= kappa) =>
  (kappa_e <> W64.one => kappa_e = W64.zero) =>
  let kappa_diff    = zeroextu32 dsep `^` W32.of_int ((65535 - lvec) %/ lvec * lvec) in
  let kappa_bit     = SETcc (TEST_32 kappa_diff kappa_diff).`5 in
  let kappa_exc_R   = kappa_e `|` zeroextu64 kappa_bit in
  (kappa_exc_R = W64.one) = (kappa_max <= kappa + 1) /\
  (kappa_exc_R <> W64.one => kappa_exc_R = W64.zero).
proof.
move => H0 Hkm Hd Hke Hke01 /=.
have Hl := gt0_l.
have HK0 : 0 <= (65535 - lvec) %/ lvec by apply divz_ge0 => //; smt(param_sets).
have HK1 : (65535 - lvec) %/ lvec * lvec <= 65535 - lvec by apply lez_floor; smt().
have Hdu := W16.to_uint_cmp dsep.
(* the difference is zero exactly when the counter reaches kappa_max * lvec *)
have Hxor : (zeroextu32 dsep `^` W32.of_int ((65535 - lvec) %/ lvec * lvec) = W32.zero) =
            (kappa + 1 = kappa_max).
+ rewrite W32.WRing.addr_eq0 /oppw /= to_uint_eq to_uint_zeroextu32 W32.of_uintK pmod_small.
  + smt().
  rewrite Hd Hkm eq_iff; split => [h | -> //].
  by apply (mulIf lvec); smt().
rewrite /SETcc /TEST_32 /rflags_of_bwop /ZF_of /= Hxor.
case (kappa_max <= kappa) => hk.
+ have -> : kappa_e = W64.one by smt().
  by rewrite (: kappa_max <= kappa + 1) 1:/#; case (kappa + 1 = kappa_max) => _ /=;
     rewrite /zeroextu64 /= ?orw0 ?orwK.
have -> : kappa_e = W64.zero by smt().
case (kappa + 1 = kappa_max) => hK /=.
+ by rewrite (: kappa_max <= kappa + 1) 1:/# /zeroextu64 /= ?or0w.
have -> : zeroextu64 W8.zero = W64.zero by rewrite /zeroextu64 /=.
by rewrite (: !kappa_max <= kappa + 1) 1:/#; smt(W64.to_uint_eq W64.to_uint0 W64.to_uint1).
qed.

(* the sizes of the parts of the signing key, against the specification *)
lemma eta_encE : n * noise_bits %/ 8 = eta_enc.
proof. by rewrite /eta_enc (: n * noise_bits = 32 * noise_bits * 8) 1:#ring mulzK. qed.

lemma s1_bytesE : n * noise_bits * lvec %/ 8 = lvec * eta_enc.
proof.
by rewrite /eta_enc (: n * noise_bits * lvec = lvec * (32 * noise_bits) * 8) 1:#ring mulzK.
qed.

lemma s2_bytesE : n * noise_bits * kvec %/ 8 = kvec * eta_enc.
proof.
by rewrite /eta_enc (: n * noise_bits * kvec = kvec * (32 * noise_bits) * 8) 1:#ring mulzK.
qed.

lemma t0_bytesE : n * d * kvec %/ 8 = kvec * 416.
proof. by rewrite (: n * d * kvec = kvec * 416 * 8) 1:#ring mulzK. qed.

lemma sk_encE : sk_enc = sk_bytes.
proof. by rewrite /sk_enc /s1_enc /s2_enc /t0_enc s1_bytesE s2_bytesE t0_bytesE; ring. qed.

lemma s2_valid_commutes (sk : W8.t Array_sk_enc.t) :
  valid_s2_bytes (Array_s2_enc.init (fun (i : int) => sk.[128 + lvec * eta_enc + i])) =>
  valid_sk_s2 (BytesSK.of_list (to_list sk)).
proof.
have Hnb : ilog 2 (Eta + Eta) + 1 = noise_bits.
+ have [] -> : Eta = 2 \/ Eta = 4 by smt(param_sets).
  + by rewrite (: 2 + 2 = 2 ^ 2) 1:// ilog_powK.
  by rewrite (: 4 + 4 = 2 ^ 3) 1:// ilog_powK.
rewrite /valid_s2_bytes /valid_sk_s2 /valid_eta_bytes Hnb => H k kb i ib.
have := H k kb i ib.
rewrite BytesSK.of_listK; 1: by rewrite size_to_list /= sk_encE.
rewrite s1_bytesE eta_encE /BitsToInteger /to_uint.
have Hnb0 : 0 < noise_bits by smt().
have Hee : eta_enc = 32 * noise_bits by done.
have Hk : (k + 1) * eta_enc <= kvec * eta_enc.
+ by apply StdOrder.IntOrder.ler_wpmul2r; smt(ge0_eta_enc).
have Hsk : 128 + lvec * eta_enc + kvec * eta_enc <= sk_enc.
+ by rewrite /sk_enc /s1_enc /s2_enc; smt(ge0_t0_enc).
have ? := ge0_eta_enc; have ? : 0 <= lvec * eta_enc by smt(gt0_l).
have ? : 0 <= k * eta_enc by smt().
pose L := take eta_enc (drop (128 + lvec * eta_enc + k * eta_enc) (to_list sk)).
have HL : size L = eta_enc.
+ by rewrite /L size_take 1:// size_drop 1:/# size_to_list; smt().
have HLn : forall p, 0 <= p < eta_enc =>
  nth witness L p = sk.[128 + lvec * eta_enc + k * eta_enc + p].
+ by move=> p hp; rewrite /L nth_take 1,2:/# nth_drop 1,2:/# get_to_list.
have ? : 0 <= noise_bits * i by smt().
have ? : noise_bits * i + noise_bits <= 8 * eta_enc by smt().
rewrite (nth_change_dfl [] witness).
+ by rewrite size_chunk 1:// size_BytesToBits HL; smt().
rewrite nth_chunk //.
+ smt().
+ by rewrite size_BytesToBits HL; smt().
suff -> : take noise_bits (drop (noise_bits * i) (BytesToBits L)) =
  mkseq (fun (j : int) =>
    (Array_eta_enc.init (fun (i0 : int) =>
       (Array_s2_enc.init (fun (i1 : int) => sk.[128 + lvec * eta_enc + i1])).[
          k * eta_enc + i0])).[(noise_bits * i + j) %/ 8].[(noise_bits * i + j) %% 8])
    noise_bits by done.
apply (eq_from_nth false).
+ by rewrite size_mkseq size_take 1:/# size_drop 1:/# size_BytesToBits HL; smt().
move=> j; rewrite size_take 1:/# size_drop 1:/# size_BytesToBits HL => hj.
have hj' : 0 <= j < noise_bits by smt().
have hp : 0 <= (noise_bits * i + j) %/ 8 < eta_enc by smt().
rewrite nth_take 1,2:/# nth_drop 1,2:/# nth_mkseq 1:// /=.
rewrite Array_eta_enc.initiE 1:// /= Array_s2_enc.initiE /=.
+ by rewrite /s2_enc; smt().
rewrite /BytesToBits (nth_flatten false 8).
+ by rewrite allP => ii; rewrite mapP => He /=; elim He => x [# ? ->]; rewrite size_w2bits'.
rewrite (nth_map witness); 1: by rewrite HL.
by rewrite get_w2bits HLn // addzA.
qed.



(* -------------------------------------------------------------------- *)
(* The epilogue of the signing declassifies the hint and the signer    *)
(* response z, then encodes the signature (the encoder leaks nothing).  *)
(* The hint and z are read back from the signature bytes: the epilogue  *)
(* trace is a function of the signature.                                *)
(* -------------------------------------------------------------------- *)
import Round ZModQ Zq VecMat PolyKVec.

op hd_cnt (y : W8.t list) (i : int) : int = to_uint (nth witness y (w_hint + i)).

op hd_prev (y : W8.t list) (i : int) : int = if i = 0 then 0 else hd_cnt y (i - 1).

op hd_pos (y : W8.t list) (lo hi : int) : poly =
  Array256.init (fun j => if has (fun k => to_uint (nth witness y k) = j) (range lo hi)
                          then Zq.one else Zq.zero).

op hd_dec (y : W8.t list) : polykvec =
  KArray.init (fun i => hd_pos y (hd_prev y i) (hd_cnt y i)).

(* the positions of the ones of polynomial i, and those of the first i  *)
(* polynomials, in the order of the encoding                            *)
op hrow (hp : polykvec) (i : int) : int list = filter (fun x => hp.[i].[x] = Zq.one) (iota_ 0 n).

op hpre (hp : polykvec) (i : int) : int list = flatten (map (hrow hp) (iota_ 0 i)).

op hint01 (hp : polykvec) : bool =
  forall i j, 0 <= i < kvec => 0 <= j < n => hp.[i].[j] = Zq.zero \/ hp.[i].[j] = Zq.one.

lemma hpreS (hp : polykvec) (i : int) : 0 <= i => hpre hp (i + 1) = hpre hp i ++ hrow hp i.
proof. by move=> hi; rewrite /hpre iotaSr // map_rcons flatten_rcons. qed.

lemma hpre_le (hp : polykvec) (i j : int) : 0 <= i <= j =>
  exists l, hpre hp j = hpre hp i ++ l.
proof.
move=> [h0 hij].
have h : forall k, 0 <= k => exists l, hpre hp (i + k) = hpre hp i ++ l.
+ apply intind => [|k hk [l hl]] /=; 1: by exists []; rewrite cats0.
  by exists (l ++ hrow hp (i + k)); rewrite addzA hpreS 1:/# hl catA.
by have [l hl] := h (j - i) _; [smt() | exists l; rewrite -hl; congr; ring].
qed.

lemma hrow_rng (hp : polykvec) (i x : int) : x \in hrow hp i => 0 <= x < n.
proof. by rewrite /hrow mem_filter mem_iota. qed.

abbrev hP (hp : polykvec) (i : int) = fun x => hp.[i].[x] = Zq.one.

lemma hfilter_le (hp : polykvec) (i j : int) : 0 <= j <= n =>
  exists l, hrow hp i = filter (hP hp i) (iota_ 0 j) ++ l.
proof.
move=> hj; exists (filter (hP hp i) (iota_ j (n - j))).
by rewrite /hrow -filter_cat -iota_add 1,2:/#; congr; congr; ring.
qed.

lemma hintBitPack_h (hp : polykvec) :
  hoare [ HintPackUnpack.hintBitPack :
      h = hp /\ size (hpre hp kvec) <= w_hint
    ==>
      size res = kvec + w_hint
   /\ (forall k, 0 <= k < size (hpre hp kvec) =>
         nth witness res k = W8.of_int (nth 0 (hpre hp kvec) k))
   /\ (forall i, 0 <= i < kvec =>
         nth witness res (w_hint + i) = W8.of_int (size (hpre hp (i + 1)))) ].
proof.
proc.
while (h = hp /\ 0 <= i <= kvec /\ size y = kvec + w_hint /\ index = size (hpre hp i) /\
   (forall k, 0 <= k < index => nth witness y k = W8.of_int (nth 0 (hpre hp i) k)) /\
   (forall i', 0 <= i' < i => nth witness y (w_hint + i') = W8.of_int (size (hpre hp (i' + 1)))) /\
   size (hpre hp kvec) <= w_hint).
+ wp; while (h = hp /\ 0 <= i < kvec /\ 0 <= j <= n /\ size y = kvec + w_hint /\
     index = size (hpre hp i ++ filter (hP hp i) (iota_ 0 j)) /\
     (forall k, 0 <= k < index =>
        nth witness y k = W8.of_int (nth 0 (hpre hp i ++ filter (hP hp i) (iota_ 0 j)) k)) /\
     (forall i', 0 <= i' < i => nth witness y (w_hint + i') = W8.of_int (size (hpre hp (i' + 1)))) /\
     size (hpre hp kvec) <= w_hint).
  + auto => /> &hr h0 hik hj0 hjn hsz hy hc hw hjn2.
    have hF : filter (hP hp i{hr}) (iota_ 0 (j{hr} + 1)) =
      if hp.[i{hr}].[j{hr}] = one then rcons (filter (hP hp i{hr}) (iota_ 0 j{hr})) j{hr}
      else filter (hP hp i{hr}) (iota_ 0 j{hr}).
    + by rewrite iotaSr 1:// filter_rcons.
    have hb : hp.[i{hr}].[j{hr}] = one =>
       size (hpre hp i{hr} ++ filter (hP hp i{hr}) (iota_ 0 j{hr})) + 1 <= w_hint.
    + move=> hpj; have [l1 hl1] := hfilter_le hp i{hr} (j{hr} + 1) _; 1: smt().
      have [l2 hl2] := hpre_le hp (i{hr} + 1) kvec _; 1: smt().
      move: hw; rewrite hl2 hpreS 1:// hl1 hF hpj /= !size_cat size_rcons; smt(size_ge0).
    rewrite hF; case: (hp.[i{hr}].[j{hr}] = one) => hpj /=; last by smt().
    have hb' := hb hpj.
    rewrite size_put hsz /= -cats1 catA; do split; 1..3: smt(size_cat).
    + move=> k hk0 hk1; rewrite nth_put 1:hsz; 1: smt(size_ge0).
      rewrite nth_cat; case: (k = size (hpre hp i{hr} ++ filter (hP hp i{hr}) (iota_ 0 j{hr}))) => hk.
      + by rewrite -hk /=.
      by rewrite ifF 1:/# ifT 1:/# hy /#.
    by move=> i' hi0 hi1; rewrite nth_put 1:hsz; [smt(size_ge0) | rewrite ifF 1:/# hc /#].
  auto => /> &hr h0 _ hsz hy hc hw hik; split.
  + by rewrite iota0 // cats0 => /= k *; apply hy.
  move=> j y0 hj0 _ hjn hsz0 hy0 hc0; have hjn' : j = n by smt().
  move: hy0; rewrite hjn' /= -/(hrow hp i{hr}) -hpreS // => hy0.
  rewrite size_put hsz0 /=.
  have [l2 hl2] := hpre_le hp (i{hr} + 1) kvec _; 1: smt().
  have hw1 : size (hpre hp (i{hr} + 1)) <= w_hint by move: hw; rewrite hl2 size_cat; smt(size_ge0).
  do split; 1,2: smt().
  + move=> k hk0 hk1; rewrite nth_put 1:hsz0; 1: smt(gt0_k).
    by rewrite ifF 1:/# hy0 /#.
  move=> i' hi0 hi1; rewrite nth_put 1:hsz0; 1: smt(gt0_k size_ge0).
  case: (i' = i{hr}) => [-> // | hne].
  by rewrite ifF 1:/# hc0 /#.
auto => /> hw; split.
+ by rewrite size_mkseq /hpre iota0 //=; smt(gt0_k size_ge0).
move=> i y hik hi0 hik2 hsz hy hc; have hi : i = kvec by smt().
by move: hy hc; rewrite hi => hy hc; do split => // k hk0 hk1; [apply hy | apply hc] => /#.
qed.

lemma hd_decK (hp : polykvec) (y : W8.t list) :
  hint01 hp => size (hpre hp kvec) <= w_hint =>
  (forall k, 0 <= k < size (hpre hp kvec) =>
     nth witness y k = W8.of_int (nth 0 (hpre hp kvec) k)) =>
  (forall i, 0 <= i < kvec =>
     nth witness y (w_hint + i) = W8.of_int (size (hpre hp (i + 1)))) =>
  hd_dec y = hp.
proof.
move=> h01 hw hy hc; have hwh : w_hint < 256 by smt(param_sets).
have hle : forall i, 0 <= i <= kvec => size (hpre hp i) <= size (hpre hp kvec).
+ by move=> i hi; have [l ->] := hpre_le hp i kvec hi; rewrite size_cat; smt(size_ge0).
have hcnt : forall i, 0 <= i < kvec => hd_cnt y i = size (hpre hp (i + 1)).
+ move=> i hi; rewrite /hd_cnt hc // W8.of_uintK modz_small //.
  by have := hle (i + 1) _; smt(size_ge0).
apply KArray.tP => i hi; rewrite KArray.initiE //=.
have -> : hd_prev y i = size (hpre hp i).
+ rewrite /hd_prev; case: (i = 0) => [-> | hi0]; 1: by rewrite /hpre iota0.
  by rewrite hcnt 1:/#.
rewrite hcnt // hpreS 1:/# size_cat.
have [l hl] := hpre_le hp (i + 1) kvec _; 1: smt().
apply Array256.tP => j hj; rewrite Array256.initiE //=.
have -> : has (fun k => to_uint (nth witness y k) = j)
            (range (size (hpre hp i)) (size (hpre hp i) + size (hrow hp i)))
          = (j \in hrow hp i).
+ rewrite eq_iff (nthP 0); split.
  + move=> /hasP [k [/mem_range hk]] /=; rewrite hy.
    + by have := hle (i + 1) _; [smt() | rewrite hpreS 1:/# size_cat; smt(size_ge0)].
    rewrite hl hpreS 1:/# -catA nth_cat ifF 1:/# nth_cat ifT 1:/#.
    pose x := nth 0 (hrow hp i) (k - size (hpre hp i)).
    have hx : 0 <= x < n.
    + by apply (hrow_rng hp i); rewrite /x mem_nth /#.
    rewrite W8.of_uintK modz_small 1:/# => <-.
    by exists (k - size (hpre hp i)) => /#.
  move=> [k [hk <-]]; apply/hasP; exists (size (hpre hp i) + k).
  rewrite mem_range; split; 1: smt(size_ge0).
  rewrite /= hy.
  + by have := hle (i + 1) _; [smt() | rewrite hpreS 1:/# size_cat; smt(size_ge0)].
  rewrite hl hpreS 1:/# -catA nth_cat ifF 1:/# nth_cat ifT 1:/# /=.
  have hx : 0 <= nth 0 (hrow hp i) k < n by apply (hrow_rng hp i); rewrite mem_nth.
  by rewrite (_ : size (hpre hp i) + k - size (hpre hp i) = k) 1:#ring modz_small 1:/#.
rewrite /hrow mem_filter mem_iota /=.
by case: (hp.[i].[j] = one) => //= ?; have := h01 i j hi hj => /#.
qed.

(* -------------------------------------------------------------------- *)
(* The signature encoding of the specification (SigEncode, Alg. 26)     *)
(* -------------------------------------------------------------------- *)

import StdBigop.Bigint BIA PolyLVec.

lemma size_hpre (hp : polykvec) : size (hpre hp kvec) = count_nonzero_coeffs_kvec hp.
proof.
rewrite /hpre size_flatten /count_nonzero_coeffs_kvec /KArray.to_list /mkseq.
rewrite -map_comp big_mapT sumzE big_mapT; apply eq_big_seq => i _ @/(\o) /=.
rewrite /hrow size_filter /count_nonzero_coeffs /Array256.to_list /mkseq count_map.
by apply eq_count => x.
qed.

lemma size_BitPack_g1 (p : poly) : size (BitPack p (gamma1 - 1) gamma1) = gamma1_enc.
proof.
rewrite size_BitPack; 1: smt(gamma1_cases).
by rewrite ilog_gamma1 G1.gamma1_encE.
qed.

(* the bytes of SigEncode: the hash, the gamma1 encodings, the hints    *)
op sig_zbytes (zp : polylvec) : W8.t list =
  flatten (map (fun i => BitPack zp.[i] (gamma1 - 1) gamma1) (iota_ 0 lvec)).

lemma size_sig_zbytes (zp : polylvec) : size (sig_zbytes zp) = z_enc.
proof.
rewrite /sig_zbytes (size_flatten_ctt gamma1_enc).
+ by move=> l /mapP [i [_ ->]]; rewrite size_BitPack_g1.
by rewrite size_map size_iota /z_enc; smt(gt0_l).
qed.

lemma sigEncode_h (c : BytesCT.t) (zp : polylvec) (hp : polykvec) :
  hoare [ SigEncDec.sigEncode :
      arg = (c, zp, hp) /\ size (hpre hp kvec) <= w_hint
    ==>
      exists hb,
        BytesSig.to_list res = BytesCT.to_list c ++ sig_zbytes zp ++ hb
     /\ size hb = kvec + w_hint
     /\ (forall k, 0 <= k < size (hpre hp kvec) =>
           nth witness hb k = W8.of_int (nth 0 (hpre hp kvec) k))
     /\ (forall i, 0 <= i < kvec =>
           nth witness hb (w_hint + i) = W8.of_int (size (hpre hp (i + 1)))) ].
proof.
proc.
wp; ecall (hintBitPack_h hp).
while (z = zp /\ 0 <= i <= lvec /\
       sigbytes = BytesCT.to_list c ++
                  flatten (map (fun i => BitPack zp.[i] (gamma1 - 1) gamma1) (iota_ 0 i))).
+ by auto => /> &hr h0 _ hi; rewrite iotaSr // map_rcons flatten_rcons catA /#.
auto => /> hw; split; 1: by rewrite iota0 // cats0; smt(gt0_l).
move=> i hi _ hi1 hb hsz hb1 hb2; have -> : i = lvec by smt().
exists hb => /=; rewrite -/(sig_zbytes zp) BytesSig.of_listK //.
rewrite !size_cat size_sig_zbytes hsz BytesCT.size_to_list /z_enc.
smt().
qed.

(* -------------------------------------------------------------------- *)
(* Reading c~, z and h back from the signature bytes                    *)
(* -------------------------------------------------------------------- *)

(* the hypotheses of the functional correctness of the encoding         *)
(* (SignatureT.signature_encode), established by the signing loop       *)
op sig_valid (z : W32.t Array_lpolys.t) (h : W32.t Array_kpolys.t) : bool =
     wpolykvec_urng (kvec_unflatten256 h) 2
  /\ count_nonzero_coeffs_kvec (liftu_wpolykvec (kvec_unflatten256 h)) <= w_hint
  /\ wpolylvec_srng (lvec_unflatten256 z) (gamma1 - 1) gamma1.

op sig_dec_zp (sg : W8.t Array_sig_enc.t) (i : int) : poly =
  BitUnpack (mkseq (fun k => sg.[ctilde + gamma1_enc * i + k]) gamma1_enc) (gamma1 - 1) gamma1.

op sig_dec_z (sg : W8.t Array_sig_enc.t) : W32.t Array_lpolys.t =
  Array_lpolys.init (fun k => W32.of_int (crepr (sig_dec_zp sg (k %/ 256)).[k %% 256])).

op sig_hb (sg : W8.t Array_sig_enc.t) : W8.t list =
  mkseq (fun k => sg.[hint_off + k]) (kvec + w_hint).

op sig_dec_h (sg : W8.t Array_sig_enc.t) : W32.t Array_kpolys.t =
  Array_kpolys.init (fun k => W32.of_int (asint (hd_dec (sig_hb sg)).[k %/ 256].[k %% 256])).

lemma w32_of_sint (w : W32.t) : W32.of_int (W32.to_sint w) = w.
proof.
apply W32.to_uint_eq; rewrite W32.of_uintK /W32.to_sint /W32.smod /=.
have /= ? := W32.to_uint_cmp w.
case: (2147483648 <= to_uint w) => hw; last by rewrite pmod_small.
by rewrite (_ : to_uint w - 4294967296 = to_uint w + (-1) * 4294967296) 1:#ring modzMDr pmod_small.
qed.

lemma nth_flatten_mapE ['a 'b] (x0 : 'b) (f : 'a -> 'b list) (s : 'a list) (n i m : int) :
     (forall x, size (f x) = n) => 0 <= i < size s => 0 <= m < n
  => nth x0 (flatten (map f s)) (n * i + m) = nth x0 (f (nth witness s i)) m.
proof.
move=> hsz rgi rgm; rewrite (BitChunking.nth_flatten x0 n).
- by apply/List.allP => x /mapP [y [_ ->]]; apply hsz.
rewrite (mulzC n) divzMDl 1:/# modzMDl pdiv_small // pmod_small //=.
by rewrite (nth_map witness).
qed.

lemma lifts_crepr (z : W32.t Array_lpolys.t) (i j : int) :
  0 <= i < lvec => 0 <= j < n => wpolylvec_srng (lvec_unflatten256 z) (gamma1 - 1) gamma1 =>
     -(gamma1 - 1) <= crepr (lifts_wpolylvec (lvec_unflatten256 z)).[i].[j] <= gamma1
  /\ W32.of_int (crepr (lifts_wpolylvec (lvec_unflatten256 z)).[i].[j])
     = (lvec_unflatten256 z).[i].[j].
proof.
move=> hi hj; rewrite /wpolylvec_srng /wpoly_srng => /LArray.allP /(_ i hi) /Array256.allP /(_ j hj) /= hr.
rewrite /lifts_wpolylvec LArray.mapiE //= /lifts_wpoly Array256.mapiE //=.
rewrite incoeffK_centered; 1,2: smt(gamma1_cases).
by rewrite w32_of_sint /#.
qed.

lemma liftu_asint (h : W32.t Array_kpolys.t) (i j : int) :
  0 <= i < kvec => 0 <= j < n => wpolykvec_urng (kvec_unflatten256 h) 2 =>
     0 <= asint (liftu_wpolykvec (kvec_unflatten256 h)).[i].[j] < 2
  /\ W32.of_int (asint (liftu_wpolykvec (kvec_unflatten256 h)).[i].[j])
     = (kvec_unflatten256 h).[i].[j].
proof.
move=> hi hj; rewrite /wpolykvec_urng /wpoly_urng => /KArray.allP /(_ i hi) /Array256.allP /(_ j hj) /= hr.
rewrite /liftu_wpolykvec KArray.mapiE //= /liftu_wpoly Array256.mapiE //=.
by rewrite incoeffK pmod_small 1:/# W32.to_uintK.
qed.

lemma liftu_hint01 (h : W32.t Array_kpolys.t) :
  wpolykvec_urng (kvec_unflatten256 h) 2 => hint01 (liftu_wpolykvec (kvec_unflatten256 h)).
proof.
move=> hr i j hi hj; have [hb _] := liftu_asint h i j hi hj hr.
case: (asint (liftu_wpolykvec (kvec_unflatten256 h)).[i].[j] = 0) => h0.
+ by left; apply asint_inj; rewrite h0 zeroE.
by right; apply asint_inj; rewrite oneE; smt().
qed.

section.

declare op sg : W8.t Array_sig_enc.t.
declare op ct : W8.t Array_ctilde.t.
declare op z : W32.t Array_lpolys.t.
declare op h : W32.t Array_kpolys.t.
declare op hb : W8.t list.

declare axiom sg_bytes :
  to_list sg = BytesCT.to_list (BytesCT.init (fun i => ct.[i]))
               ++ sig_zbytes (lifts_wpolylvec (lvec_unflatten256 z)) ++ hb.

local lemma ctE : ctilde = lambda %/ 4 by rewrite /ctilde.

local lemma sgE (k : int) : sg.[k] = nth witness (to_list sg) k.
proof. by rewrite Array_sig_enc.get_to_list. qed.

local lemma size_ct : size (BytesCT.to_list (BytesCT.init (fun i => ct.[i]))) = ctilde.
proof. by rewrite BytesCT.size_to_list ctE; smt(ctilde16). qed.

lemma sig_zp_bytesE (i : int) : 0 <= i < lvec =>
  mkseq (fun k => sg.[ctilde + gamma1_enc * i + k]) gamma1_enc
  = BitPack (lifts_wpolylvec (lvec_unflatten256 z)).[i] (gamma1 - 1) gamma1.
proof.
move=> hi.
apply (eq_from_nth witness); 1: by rewrite size_mkseq size_BitPack_g1; smt(gt0_gamma1_enc).
move=> k; rewrite size_mkseq => hk; rewrite nth_mkseq 1:/# /= sgE sg_bytes -catA.
have hg := gt0_gamma1_enc.
rewrite nth_cat size_ct ifF 1:/# nth_cat size_sig_zbytes ifT.
+ have : gamma1_enc * (i + 1) <= gamma1_enc * lvec by apply StdOrder.IntOrder.ler_wpmul2l; smt().
  rewrite /z_enc; smt().
rewrite (_ : ctilde + gamma1_enc * i + k - ctilde = gamma1_enc * i + k) 1:#ring.
rewrite /sig_zbytes (nth_flatten_mapE witness _ _ gamma1_enc) //.
+ by move=> x; rewrite size_BitPack_g1.
+ by rewrite size_iota; smt().
by rewrite nth_iota.
qed.

lemma sig_dec_zE : wpolylvec_srng (lvec_unflatten256 z) (gamma1 - 1) gamma1 => sig_dec_z sg = z.
proof.
move=> hr; apply Array_lpolys.tP => k hk; rewrite Array_lpolys.initiE //=.
have [hq hm] := blk_idx lvec 256 k _ _; 1: by []; 1: by move: hk; rewrite /lpolys.
rewrite /sig_dec_zp sig_zp_bytesE // BitPackK; 1: smt(gamma1_cases).
+ by move=> j hj; have [] := lifts_crepr z (k %/ 256) j hq hj hr.
by have [_ ->] := lifts_crepr z (k %/ 256) (k %% 256) hq hm hr; rewrite -lvec_unflatten256iE.
qed.

lemma sig_dec_hE :
  let hp = liftu_wpolykvec (kvec_unflatten256 h) in
  wpolykvec_urng (kvec_unflatten256 h) 2 => count_nonzero_coeffs_kvec hp <= w_hint =>
  size hb = kvec + w_hint =>
  (forall k, 0 <= k < size (hpre hp kvec) =>
     nth witness hb k = W8.of_int (nth 0 (hpre hp kvec) k)) =>
  (forall i, 0 <= i < kvec =>
     nth witness hb (w_hint + i) = W8.of_int (size (hpre hp (i + 1)))) =>
  sig_dec_h sg = h.
proof.
move=> /= hu hcnt hsz hy hc.
have hhb : sig_hb sg = hb.
+ apply (eq_from_nth witness); 1: by rewrite size_mkseq hsz; smt(gt0_k size_ge0).
  move=> k; rewrite size_mkseq => hk; rewrite nth_mkseq 1:/# /= sgE sg_bytes.
  rewrite nth_cat size_cat size_ct size_sig_zbytes -/hint_off ifF; 1: smt().
  by congr; rewrite /hint_off; ring.
have hd := hd_decK _ hb (liftu_hint01 h hu) _ hy hc; 1: by rewrite size_hpre.
apply Array_kpolys.tP => k hk; rewrite Array_kpolys.initiE //= hhb hd.
have [hq hm] := blk_idx kvec 256 k _ _; 1: by []; 1: by move: hk; rewrite /kpolys.
by have [_ ->] := liftu_asint h (k %/ 256) (k %% 256) hq hm hu; rewrite -kvec_unflatten256iE.
qed.

end section.

(* -------------------------------------------------------------------- *)
(* The epilogue of the signing: its leakage is a function of the        *)
(* signature it outputs                                                 *)
(* -------------------------------------------------------------------- *)
(* The epilogue of the signing: its leakage is a function of the        *)
(* signature it outputs                                                 *)
(* -------------------------------------------------------------------- *)

(* the trace of the epilogue when the exiting iteration passed: the     *)
(* declassified hint and signer response (the encoding leaks nothing)   *)
op epilogue_leak (z : W32.t Array_lpolys.t) (h : W32.t Array_kpolys.t) : leakages =
  [Leak_arrW32 (Array_kpolys.to_list h); Leak_arrW32 (Array_lpolys.to_list z)].

(* the same trace, read off the signature bytes                         *)
op sig_leak (sg : W8.t Array_sig_enc.t) : leakages =
  epilogue_leak (sig_dec_z sg) (sig_dec_h sg).

lemma signature____encode_dec (ct : W8.t Array_ctilde.t) (z : W32.t Array_lpolys.t)
    (h : W32.t Array_kpolys.t) :
  hoare [ M.signature____encode :
      arg.`2 = ct /\ arg.`3 = z /\ arg.`4 = h /\ sig_valid z h
    ==> sig_dec_z res = z /\ sig_dec_h res = h ].
proof.
case: (sig_valid z h) => hv; last by conseq (: false ==> _) => //.
have E : equiv [ M.signature____encode ~ SigEncDec.sigEncode :
     arg{2} = (BytesCT.init (fun i => ct.[i]), lifts_wpolylvec (lvec_unflatten256 z),
               liftu_wpolykvec (kvec_unflatten256 h))
  /\ arg{1}.`2 = ct /\ arg{1}.`3 = z /\ arg{1}.`4 = h /\ sig_valid z h
  ==> BytesSig.to_list res{2} = to_list res{1} ].
+ by symmetry; conseq (signature_encode ct z h) => /> /#.
conseq E (sigEncode_h (BytesCT.init (fun i => ct.[i])) (lifts_wpolylvec (lvec_unflatten256 z))
                      (liftu_wpolykvec (kvec_unflatten256 h))).
+ move=> &1 [#] 3!-> _; exists (BytesCT.init (fun i => ct.[i]),
    lifts_wpolylvec (lvec_unflatten256 z), liftu_wpolykvec (kvec_unflatten256 h)) => /=.
  by rewrite hv size_hpre; smt().
move=> &1 &2 heq [hb [hsg [hsz [hy hc]]]].
move: hsg; rewrite heq => hl.
case: hv => hu [hcnt hr]; split.
+ exact (sig_dec_zE _ _ _ _ hl hr).
exact (sig_dec_hE _ _ _ _ _ hl hu hcnt hsz hy hc).
qed.

(* the epilogue trace on a valid (z, h) is sig_leak of the signature    *)
lemma signature____encode_epilogue (ct : W8.t Array_ctilde.t) (z : W32.t Array_lpolys.t)
    (h : W32.t Array_kpolys.t) :
  hoare [ M.signature____encode :
      arg.`2 = ct /\ arg.`3 = z /\ arg.`4 = h /\ sig_valid z h
    ==> epilogue_leak z h = sig_leak res ].
proof.
conseq (signature____encode_dec ct z h) => // &hr _ r [hz hh].
by rewrite /sig_leak hz hh.
qed.

(* the encoding of the signature: the bytes of SigEncode, and the       *)
(* epilogue trace read off them                                         *)
lemma signature_encode_leak (_ct : W8.t Array_ctilde.t) (_z : W32.t Array_lpolys.t)
      (_h : W32.t Array_kpolys.t) :
    equiv [ SigEncDec.sigEncode ~ M.signature____encode :
       arg{1}.`1 = BytesCT.init (fun i => _ct.[i])
    /\ arg{1}.`2 = lifts_wpolylvec (lvec_unflatten256 _z)
    /\ arg{1}.`3 = liftu_wpolykvec (kvec_unflatten256 _h)
    /\ wpolykvec_urng (kvec_unflatten256 _h) 2
    /\ count_nonzero_coeffs_kvec (liftu_wpolykvec (kvec_unflatten256 _h)) <= w_hint
    /\ wpolylvec_srng (lvec_unflatten256 _z) (gamma1-1) gamma1
    /\ arg{2}.`2 = _ct
    /\ arg{2}.`3 = _z
    /\ arg{2}.`4 = _h
       ==>
       BytesSig.to_list res{1} = to_list res{2} /\
       epilogue_leak _z _h = sig_leak res{2} ].
proof.
by conseq (signature_encode _ct _z _h) _ (signature____encode_epilogue _ct _z _h) => //.
qed.


(* ==================================================================== *)
(* The trace of the signing procedure of the code as a function of the  *)
(* trace of the specification (sign_derand) and of the signature it     *)
(* returns.                                                             *)
(*                                                                      *)
(* The code declassifies:                                               *)
(*   - the seed rho of A;                                               *)
(*   - per iteration of the signing loop: c~, the flags of the          *)
(*     rejection tests (SignNormChecksT) and the flag of the iteration; *)
(*   - when a signature is returned: the hint and z.                    *)
(* The specification leaks more: rho, the trace of ExpandA, the NTT of  *)
(* t0, and per iteration c~, the trace of SampleInBall, the NTT of c    *)
(* and the indices of the rejection cascades. The trace of the code is  *)
(* a projection of it, except for the flag of the test ||c t0|| <       *)
(* gamma2 (ML-DSA-44), computed from the NTTs of c and t0 of the spec   *)
(* trace; its epilogue is read off the signature.                       *)
(* ==================================================================== *)

(* -------------------------------------------------------------------- *)
(* Decoding the declassified values of the spec trace                   *)
op decl_int (d : Leakage.decl) : int =
  with d = Leakage.Int x => x
  with d = Leakage.List _ => 0.

op decl_list (d : Leakage.decl) : Leakage.decl list =
  with d = Leakage.Int _ => []
  with d = Leakage.List l => l.

op bytes_of (d : Leakage.decl) : W8.t list =
  map (fun x => W8.of_int (decl_int x)) (decl_list d).

op poly_of (d : Leakage.decl) : poly =
  Array256.of_list witness (map (fun x => incoeff (decl_int x)) (decl_list d)).

op kvec_of (d : Leakage.decl) : polykvec =
  KArray.of_list witness (map poly_of (decl_list d)).

(* -------------------------------------------------------------------- *)
(* The flags of an iteration                                            *)

(* the test ||c t0|| < gamma2, from the NTT of t0 and of c              *)
op ct0_ok (t0h : polykvec) (ch : poly) : bool =
  PolyKVec.infnorm_lt (invnttv (ntt_smul ch t0h)) gamma2.

(* the flag entering the hint test: the flag of the z and w0 - c s2     *)
(* tests, or the c t0 test (ML-DSA-44; for ML-DSA-65 and 87 the test    *)
(* is compiled out, and ||c t0|| < gamma2 always holds)                 *)
op hint_in (f2 : W64.t) (b : bool) : W64.t =
  if f2 <> W64.zero then f2 else if b then W64.zero else W64.one.

op code_trace_ct0 (zf rf : int option) (b : bool) (hf : int option) : leakages =
  let f1 = flag_out W64.zero zf in
  let f2 = flag_out f1 rf in
  let fh = hint_in f2 b in
  flags_leak W64.zero zf lvec ++ flags_leak f1 rf kvec ++ flags_leak fh hf kvec ++
  [Leak_W64 (flag_out fh hf)].

(* the code trace of an iteration: c~ (bytes ct), then the flags; the   *)
(* NTT ch of c only gives the c t0 test                                 *)
op iter_leak (t0h : polykvec) (ct : W8.t list) (ch : poly) (zf rf hf : int option) : leakages =
  Leak_arrW8 ct :: code_trace_ct0 zf rf (ct0_ok t0h ch) hf.

(* The trace of the iterations read off the spec trace, item by item:   *)
(* m is the position in the iteration (0: c~, 1, 2: SampleInBall, 3:    *)
(* the NTT of c, 4, 5, 6: the indices of the cascades), ct and ch the   *)
(* c~ and c of the iteration, the trace of the iteration is produced at *)
(* its last item.                                                       *)
op fit (t0h : polykvec) (m : int) (ct : W8.t list) (ch : poly) (l : Leakage.leakage) : leakages =
  with l = [] => []
  with l = d :: l' =>
    if m = 0 then fit t0h 1 (bytes_of d) ch l'
    else if m = 1 then fit t0h 2 ct ch l'
    else if m = 2 then fit t0h 3 ct ch l'
    else if m = 3 then fit t0h 4 ct (poly_of d) l'
    else if m = 4 then
      (if oi_of d = None then fit t0h 5 ct ch l'
       else iter_leak t0h ct ch (oi_of d) None None ++ fit t0h 0 ct ch l')
    else if m = 5 then
      (if oi_of d = None then fit t0h 6 ct ch l'
       else iter_leak t0h ct ch None (oi_of d) None ++ fit t0h 0 ct ch l')
    else iter_leak t0h ct ch None None (oi_of d) ++ fit t0h 0 ct ch l'.

(* -------------------------------------------------------------------- *)
(* The epilogue, from the signature: the hint and z,                   *)
(* decoded from the signature                                           *)
op epi_leak (out : BytesSig.t option) : leakages =
  with out = None => []
  with out = Some s => sig_leak (Array_sig_enc.of_list witness (BytesSig.to_list s)).

(* -------------------------------------------------------------------- *)
(* The trace of the code as a function of the spec trace and output:    *)
(* rho, the iterations (the trace of ExpandA is skipped, t0h is read to *)
(* compute the c t0 tests), the epilogue                                *)
op sign_leak (l : Leakage.leakage) (out : BytesSig.t option) : leakages =
  let rho = bytes_of (nth (Leakage.Int 0) l 0) in
  let t0h = kvec_of (nth (Leakage.Int 0) l (kvec * lvec + 1)) in
  Leak_arrW8 rho :: fit t0h 0 [] witness (drop (kvec * lvec + 2) l) ++ epi_leak out.

(* ==================================================================== *)
(* The trace of the iterations, by iteration                            *)
(* ==================================================================== *)

(* an iteration: c~, the NTT of c, the indices of the cascades          *)
type iter_t = BytesCT.t * poly * int option * int option * int option.

op spec_iter (it : iter_t) : Leakage.leakage =
  ctilde_leak it.`1 ++ (sampleInBall it.`1).`2 ++ poly_leak it.`2 ++
  spec_trace it.`3 it.`4 it.`5.

op impl_iter (t0h : polykvec) (it : iter_t) : leakages =
  iter_leak t0h (BytesCT.to_list it.`1) it.`2 it.`3 it.`4 it.`5.

(* the indices of the cascades are not negative, when they are leaked   *)
op ge0o (o : int option) : bool = forall i, o = Some i => 0 <= i.

op iter_wf (it : iter_t) : bool =
  ge0o it.`3 /\ (it.`3 = None => ge0o it.`4 /\ (it.`4 = None => ge0o it.`5)).

op spre (rho : Bytes32.t) (t0h : polykvec) : Leakage.leakage =
  rho_leak rho ++ expandA_leak rho ++ kvec_leak t0h.

op ipre (rho : Bytes32.t) : leakages = [Leak_arrW8 (Bytes32.to_list rho)].

(* -------------------------------------------------------------------- *)
lemma bytes_ofE (l : W8.t list) : bytes_of (bytes_decl l) = l.
proof.
rewrite /bytes_of /bytes_decl /= -map_comp.
by rewrite (eq_map _ idfun) ?map_id // => b; rewrite /(\o) /= W8.to_uintK.
qed.

lemma poly_ofE (p : poly) : poly_of (poly_decl p) = p.
proof.
rewrite /poly_of /poly_decl /= -map_comp.
rewrite (eq_map _ idfun); 1: by move=> c; rewrite /(\o) /= asintK.
by rewrite map_id; apply Array256.to_listK.
qed.

lemma kvec_ofE (v : polykvec) : kvec_of (head (Leakage.Int 0) (kvec_leak v)) = v.
proof.
rewrite /kvec_of /kvec_leak /= -map_comp.
rewrite (eq_map _ idfun); 1: by move=> p; rewrite /(\o) poly_ofE.
by rewrite map_id; apply KArray.to_listK.
qed.


lemma size_sib (ct : BytesCT.t) : (sampleInBall ct).`2 = [nth (Leakage.Int 0) (sampleInBall ct).`2 0; nth (Leakage.Int 0) (sampleInBall ct).`2 1].
proof. by rewrite /sampleInBall. qed.

lemma fit_iter (t0h : polykvec) (it : iter_t) (ct : W8.t list) (ch : poly) (l : Leakage.leakage) :
  iter_wf it =>
  fit t0h 0 ct ch (spec_iter it ++ l) =
  impl_iter t0h it ++ fit t0h 0 (BytesCT.to_list it.`1) it.`2 l.
proof.
case: it => c h zf rf hf /= [hz hzr].
rewrite /spec_iter /impl_iter /= ctilde_leakE size_sib /=.
move: hz hzr => /= hz hzr.
rewrite bytes_ofE /poly_leak /= poly_ofE /spec_trace.
case: zf hz hzr => [|i] hz hzr /=; last first.
- have hi := hz i _ => //.
  rewrite /Leakage.oileak /= (_ : i <> -1) 1:/# /=.
  by rewrite /iter_leak /code_trace_ct0 /flag_out /flags_leak /hint_in /= !one_neq0.
have [hr hrh] := hzr _ => //.
rewrite /Leakage.oileak /=.
case: rf hr hrh hzr => [|j] hr hrh hzr /=; last first.
- have hj := hr j _ => //.
  rewrite (_ : j <> -1) 1:/# /=.
  by rewrite /iter_leak /code_trace_ct0 /flag_out /flags_leak /hint_in /= !one_neq0.
have hh := hrh _ => //.
case: hf hh hrh hzr => [|k] hh hrh hzr //=.
have hk := hh k _ => //.
by rewrite (_ : k <> -1) 1:/#.
qed.

lemma fit_iters (t0h : polykvec) (its : iter_t list) (ct : W8.t list) (ch : poly) :
  all iter_wf its =>
  fit t0h 0 ct ch (flatten (map spec_iter its)) = flatten (map (impl_iter t0h) its).
proof.
elim: its ct ch => [|it its ih] ct ch //= [hit hits].
by rewrite !flatten_cons fit_iter // ih.
qed.

lemma size_expandA_leak (rho : Bytes32.t) : size (expandA_leak rho) = kvec * lvec.
proof. by rewrite /expandA_leak /expandA_leak_n size_map size_iota; smt(gt0_k gt0_l). qed.

lemma sign_leakE (rho : Bytes32.t) (t0h : polykvec) (its : iter_t list) (out : BytesSig.t option) :
  all iter_wf its =>
  sign_leak (spre rho t0h ++ flatten (map spec_iter its)) out =
  ipre rho ++ flatten (map (impl_iter t0h) its) ++ epi_leak out.
proof.
move=> hwf; rewrite /sign_leak /spre /ipre /=.
have hs := size_expandA_leak rho.
rewrite /rho_leak /= bytes_ofE.
have hkl : 0 < kvec * lvec by smt(gt0_k gt0_l).
rewrite (_ : (kvec * lvec + 1 = 0) = false) 1:/# (_ : (kvec * lvec + 2 <= 0) = false) 1:/# /=.
rewrite -!catA nth_cat hs /= drop_cat hs /= (_ : kvec * lvec + 1 - kvec * lvec = 1) 1:/# /kvec_leak /=.
rewrite -/(kvec_leak t0h) (_ : (kvec * lvec + 1 < kvec * lvec) = false) 1:/# /= drop0.
have := kvec_ofE t0h; rewrite /kvec_leak /= => ->.
by rewrite fit_iters.
qed.

(* -------------------------------------------------------------------- *)
(* The invariant of the signing loop on the traces                      *)
op leak_inv (rho : Bytes32.t) (t0h : polykvec) (ls : Leakage.leakage) (li : leakages) : bool =
  exists its, all iter_wf its /\
    ls = spre rho t0h ++ flatten (map spec_iter its) /\
    li = ipre rho ++ flatten (map (impl_iter t0h) its).

lemma leak_inv0 rho t0h : leak_inv rho t0h (spre rho t0h) (ipre rho).
proof. by exists [] => /=; rewrite !cats0. qed.

lemma leak_inv_step rho t0h ls li (it : iter_t) :
  leak_inv rho t0h ls li => iter_wf it =>
  leak_inv rho t0h (ls ++ spec_iter it) (li ++ impl_iter t0h it).
proof.
move=> [its [hw [-> ->]]] hit; exists (rcons its it).
by rewrite -cats1 all_cat /= hit hw /= !map_cat !flatten_cat /= !flatten_seq1 -!catA.
qed.

lemma leak_inv_final rho t0h ls li out :
  leak_inv rho t0h ls li => li ++ epi_leak out = sign_leak ls out.
proof. by move=> [its [hw [-> ->]]]; rewrite sign_leakE. qed.

(* the flags of an iteration, from the indices of the code              *)
lemma flag_out_ne0 (f : W64.t) (o : int option) : f <> W64.zero => flag_out f o = f.
proof. by rewrite /flag_out => ->. qed.

lemma flags_leak_ne0 (f : W64.t) (o : int option) (k : int) :
  f <> W64.zero => flags_leak f o k = [Leak_W64 f].
proof. by rewrite /flags_leak => ->. qed.

lemma flag_out1 (o : int option) : flag_out W64.one o = W64.one.
proof. by apply/flag_out_ne0/one_neq0. qed.

lemma flags_leak1 (o : int option) (k : int) : flags_leak W64.one o k = [Leak_W64 W64.one].
proof. by apply/flags_leak_ne0/one_neq0. qed.

lemma hint_in1 (b : bool) : hint_in W64.one b = W64.one.
proof. by rewrite /hint_in one_neq0. qed.

lemma flag_out_some (i : int) : flag_out W64.zero (Some i) = W64.one.
proof. by rewrite /flag_out. qed.

lemma flag_out_none : flag_out W64.zero None = W64.zero.
proof. by rewrite /flag_out. qed.

(* the flag returned by a test, from its spec                           *)
lemma flag_outE (f fin : W64.t) (o : int option) :
  (f = W64.zero \/ f = W64.one) => (fin = W64.zero \/ fin = W64.one) =>
  (f = W64.zero <=> fin = W64.zero /\ o = None) =>
  f = flag_out fin o.
proof.
have h1 := one_neq0.
rewrite /flag_out => hf hfin he.
case: (fin = W64.zero) => hz /=; last by smt().
by case: (o = None) => ho /=; smt().
qed.

lemma flag_out01 (fin : W64.t) (o : int option) :
  (fin = W64.zero \/ fin = W64.one) =>
  flag_out fin o = W64.zero \/ flag_out fin o = W64.one.
proof. by rewrite /flag_out; smt(). qed.

lemma code_trace_ct0E (zf rf rf' hf hf' : int option) (b : bool) :
  (zf = None => rf' = rf) =>
  (zf = None => rf = None => b => hf' = hf) =>
  flags_leak W64.zero zf lvec ++ flags_leak (flag_out W64.zero zf) rf' kvec ++
  flags_leak (hint_in (flag_out (flag_out W64.zero zf) rf') b) hf' kvec ++
  [Leak_W64 (flag_out (hint_in (flag_out (flag_out W64.zero zf) rf') b) hf')] =
  code_trace_ct0 zf rf b hf.
proof.
have h1 := one_neq0.
rewrite /code_trace_ct0 /=.
case: zf => [|i] /=; last by rewrite flag_out_some ?flag_out1 ?hint_in1 ?flag_out1 ?flags_leak1.
move=> -> /=; rewrite flag_out_none.
case: rf => [|j] /=; last by rewrite flag_out_some ?flag_out1 ?hint_in1 ?flag_out1 ?flags_leak1.
rewrite flag_out_none; case: b => hb hh /=.
- by rewrite hh.
by rewrite /hint_in /= ?flag_out1 ?flags_leak1.
qed.

lemma ct_rt (ct : BytesCT.t) :
  BytesCT.init (fun i => (Array_ctilde.of_list witness (BytesCT.to_list ct)).[i]) = ct.
proof.
apply BytesCT.tP => i hi; rewrite BytesCT.initiE //= Array_ctilde.get_of_list.
- by move: hi; rewrite /ctilde.
by rewrite BytesCT.get_to_list.
qed.

lemma ct_rt2 (ct : BytesCT.t) :
  BytesCT.of_list (Array_ctilde.to_list (Array_ctilde.of_list witness (BytesCT.to_list ct))) = ct.
proof.
rewrite Array_ctilde.of_listK; 1: by rewrite BytesCT.size_to_list.
by apply BytesCT.to_listK.
qed.

lemma ct_rt3 (cth : W8.t Array_ctilde.t) :
  BytesCT.to_list (BytesCT.init (fun i => cth.[i])) = Array_ctilde.to_list cth.
proof.
apply (eq_from_nth witness); 1: by rewrite BytesCT.size_to_list Array_ctilde.size_to_list.
move=> i; rewrite BytesCT.size_to_list => hi.
by rewrite BytesCT.get_to_list BytesCT.initiE 1:/# /=.
qed.

lemma ge0o_zfail (z : polylvec) : ge0o (zfail_idx z).
proof. by rewrite zfail_idxE => i /first_fail_ge0. qed.

lemma ge0o_r0fail (r : polykvec) : ge0o (r0fail_idx r).
proof. by rewrite r0fail_idxE => i /first_fail_ge0. qed.

lemma ge0o_hintfail (h : polykvec) : ge0o (hintfail_idx h).
proof. by rewrite hintfail_idxE => i /first_fail_ge0. qed.

(* -------------------------------------------------------------------- *)
(* The step of the invariant at the end of an iteration                 *)
lemma final_leak rho t0h ls0 li0 (ct : BytesCT.t) (cth : W8.t Array_ctilde.t)
      (ch : poly) (zfi rfi hfi : int option) (b : bool)
      (L : Leakage.leakage) (LI : leakages) :
  leak_inv rho t0h ls0 li0 =>
  BytesCT.to_list ct = Array_ctilde.to_list cth =>
  b = ct0_ok t0h ch =>
  ge0o zfi => (zfi = None => ge0o rfi) => (zfi = None => rfi = None => ge0o hfi) =>
  L = ls0 ++ spec_iter (ct, ch, zfi, rfi, hfi) =>
  LI = li0 ++ [Leak_arrW8 (Array_ctilde.to_list cth)] ++
       flags_leak W64.zero zfi lvec ++ flags_leak (flag_out W64.zero zfi) rfi kvec ++
       flags_leak (hint_in (flag_out (flag_out W64.zero zfi) rfi) b) hfi kvec ++
       [Leak_W64 (flag_out (hint_in (flag_out (flag_out W64.zero zfi) rfi) b) hfi)] =>
  leak_inv rho t0h L LI.
proof.
move=> HL hct hb hz hr hh -> ->.
have := leak_inv_step _ _ _ _ (ct, ch, zfi, rfi, hfi) HL _; 1: by rewrite /iter_wf /= /#.
rewrite /impl_iter /iter_leak /= hct -hb.
rewrite -(code_trace_ct0E zfi rfi rfi hfi hfi b) //.
by rewrite -!catA.
qed.


(* ==================================================================== *)
(* The signing procedure against sign_eager, correctness and trace in   *)
(* one equivalence                                                      *)
(* ==================================================================== *)
lemma sign_eager_correct _m :
    kappa_max = (65535 - lvec) %/ lvec =>
    equiv [ MLDSA(MLDSA_XOFA, MLDSA_XOFS, MLDSA_XOF_SIB, SIB_RO).sign_eager
            ~ M.__sign_internal :
       Glob.mem{2} = _m
    /\ sk{1} = BytesSK.of_list (to_list signing_key{2})
    /\ rnd_to_list coins{1} = to_list randomness{2}
    /\ 0 <= context_size{2} <= 255
    /\ 0 <= message_size{2}
    /\ 0 <= context_pointer{2} /\ context_pointer{2} + context_size{2} < W64.modulus
    /\ message_pointer{2} + message_size{2} < W64.modulus
    /\ m{1} = [W8.zero; W8.of_int context_size{2}]
              ++ memread _m context_pointer{2} context_size{2}
              ++ memread _m message_pointer{2} message_size{2}
    /\ valid_s1_bytes (Array_s1_enc.init (fun i => signing_key{2}.[128 + i]))
    /\ valid_s2_bytes (Array_s2_enc.init (fun i => signing_key{2}.[128 + lvec * eta_enc + i]))
       ==>
       Glob.mem{2} = _m
    /\ (res{1}.`1 = None <=> res{2}.`3 = -W64.one /\ res{2}.`2 = Array_sig_enc.create W8.zero)
    /\ (res{1}.`1 <> None =>
          BytesSig.to_list (oget res{1}.`1) = to_list res{2}.`2 /\
          res{2}.`3 = W64.zero)
    /\ res{2}.`1 = sign_leak res{1}.`2 res{1}.`1 ].
proof.
move => Hkappa_max.
have Hsk_bytes : sk_bytes = 128 + lvec * eta_enc + kvec * eta_enc + kvec * 416.
+ by rewrite -sk_encE.
have ? : 0 <= lvec * eta_enc by smt(gt0_l ge0_eta_enc).
have ? : 0 <= kvec * eta_enc by smt(gt0_k ge0_eta_enc).
have ? := gt0_k.
have Hkm0 : 0 < kappa_max by rewrite Hkappa_max; smt(param_sets).
proc => /=.
conseq (: _ ==>
        (zh{1} = None <=> result{2} = - one /\ signature{2} = Array_sig_enc.create W8.zero) /\
  (zh{1} <> None =>
   BytesSig.to_list sigma{1} = to_list signature{2} /\ result{2} = zero) /\
  leak{2} = sign_leak leakage{1} (if zh{1} = None then None else Some sigma{1})); 1: by smt().
seq 5 26 : (#pre /\ leak{2} = []); 1: by auto.
(* ── SkDecode (spec only) ── *)
seq 1 0 : (#pre /\
    rho{1} = Bytes32.of_list (take 32 (BytesSK.to_list sk{1})) /\
    _K{1} = Bytes32.of_list (take 32 (drop 32 (BytesSK.to_list sk{1}))) /\
    tr{1} = Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list sk{1}))) /\
    s1{1} = LArray.init (fun i =>
        BitUnpack (take ((n * noise_bits) %/ 8)
                        (drop (128 + i * ((n * noise_bits) %/ 8)) (BytesSK.to_list sk{1})))
                  Eta Eta) /\
    s2{1} = KArray.init (fun i =>
        BitUnpack (take ((n * noise_bits) %/ 8)
                        (drop (128 + s1_bytes + i * ((n * noise_bits) %/ 8)) (BytesSK.to_list sk{1})))
                  Eta Eta) /\
    t0{1} = KArray.init (fun i =>
        BitUnpack (take ((n * d) %/ 8)
                        (drop (128 + s1_bytes + s2_bytes + i * ((n * d) %/ 8)) (BytesSK.to_list sk{1})))
                  (2^(d-1)-1) (2^(d-1))));
   1: by ecall{1} (skDecode_corr sk{1}); auto => |> *; smt().
have Hseed : forall (sk : W8.t Array_sk_enc.t),
  Bytes32.of_list (to_list (Array32.init (fun i => sk.[i]))) =
  Bytes32.of_list (take 32 (BytesSK.to_list (BytesSK.of_list (to_list sk)))).
- move=> sk; rewrite Bytes32.tP => k kb.
  by rewrite !Bytes32.get_of_list // get_to_list initiE 1:/# /= nth_take 1,2:/# /= BytesSK.get_of_list 1:/# get_to_list.
(* ── rho is declassified ── *)
seq 4 2 : (#{/~leak{2}}pre /\ s1h{1} = nttv s1{1} /\ s2h{1} = nttv s2{1} /\ t0h{1} = nttv t0{1} /\
           leakage{1} = rho_leak rho{1} /\
           seed_for_matrix_A{2} = Array32.init (fun i => signing_key{2}.[0 + i]) /\
           leak{2} = [Leak_arrW8 (Bytes32.to_list rho{1})]).
- auto => |> &1 &2 *; have := Hseed signing_key{2}.
  rewrite (_ : (fun i => signing_key{2}.[0 + i]) = "_.[_]" signing_key{2}) 1:/# => <-.
  by rewrite Bytes32.of_listK // size_to_list.
(* ── ExpandA ~ sample____matrix_A ── *)
seq 1 1 : (#pre /\ liftu_wpolymat (mat_unflatten256 matrix_A{2}) = _A{1} /\
           wpolymat_urng (mat_unflatten256 matrix_A{2}) q /\ al{1} = expandA_leak rho{1}).
+ wp; ecall{1} (ExpandA_correct rho{1}).
  ecall{2} (matrix_A_correct seed_for_matrix_A{2}).
  auto => |> &1 &2.
  by move => 9? r h1 _; rewrite h1 -Hseed.
clear Hseed.
seq 3 0 : (#{/~leakage{1}}pre /\ leakage{1} = spre rho{1} t0h{1} /\ mu{1} = H_mu tr{1} m{1}).
- by auto => /> &1 &2 *; rewrite /spre.
seq 0 2 : #pre; 1: by auto => />; rewrite /SLH64.protect_ptr.
(* ── derive_message_representative ── *)
seq 0 1 : (#pre /\
    message_representative{2} =
      Array64.of_list witness (Bytes64.to_list mu{1})).
+ wp; ecall{2} (derive_message_representative_ph
              (Array64.init (fun i => signing_key{2}.[64 + i]))
              (memread _m context_pointer{2} context_size{2})
              (memread _m message_pointer{2} message_size{2})).
  wp; skip => |> &1 &2 *; do split.
  + rewrite size_memread; smt(W64.to_uint_cmp).
  + rewrite size_memread; smt(W64.to_uint_cmp).
  + rewrite size_memread; smt(W64.to_uint_cmp).
  + rewrite size_memread; smt(W64.to_uint_cmp).
  move => 4?; congr;congr;congr.
  + rewrite Bytes64.tP => k kb.
    by rewrite !Bytes64.get_of_list // get_to_list initiE 1:/# /= nth_take 1,2:/# nth_drop 1,2:/# BytesSK.of_listK ?size_to_list /#.
  by rewrite size_memread 1:/# /truncateu8 W64.of_uintK (pmod_small _ W64.modulus) //; smt().
(* ── rhopp = H_rhopp _K coins mu, derive_seed_for_mask ── *)
sp 1 0.
seq 0 3 : #pre; 1: by auto => />; rewrite /SLH64.protect_ptr.
seq 0 1 : (#pre /\
    seed_for_mask{2} = Array64.of_list witness (Bytes64.to_list rhopp{1})).
+ wp; ecall{2} (derive_seed_for_mask_ph
              (Array32.init (fun i => signing_key{2}.[32 + i]))
              randomness{2}
              message_representative{2}
              seed_for_mask{2}).
  wp; skip => |> &1 &2 <- 9?; rewrite /H_rhopp.
  rewrite !Bytes64.of_listK ?Keccak1600_Spec.size_SHAKE256 //;1,2: by rewrite size_take // size_drop // size_BytesSK /#.
  rewrite Bytes32.of_listK; 1: by rewrite size_take // size_drop // size_BytesSK /#.
  rewrite BytesSK.of_listK; 1: by rewrite size_to_list /#.
  congr;congr;congr.
  + congr;apply (eq_from_nth witness); 1: by rewrite size_to_list // size_take // size_drop // size_to_list /#.
    move => i; rewrite size_to_list /= => ib; rewrite nth_take 1,2:/# initiE 1:/# /= nth_drop /#.
    by rewrite of_listK ?Keccak1600_Spec.size_SHAKE256 //.
seq 0 2 : #pre; 1: by auto => />; rewrite /SLH64.protect_ptr.
(* ── decoding s1, s2, t0 ── *)
seq 0 1 : (#pre /\
    lifts_wpolylvec (lvec_unflatten256 s1{2}) = s1{1} /\
    wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta).
+ wp; ecall{2} (s1_decode_ph (Array_s1_enc.init (fun i => signing_key{2}.[128 + i]))).
  auto => |> &1 &2.
  move => 10? rr Hfun Hrng.
  rewrite Hfun tP => k kb.
  rewrite initiE 1:/# /= mapiE 1:/# /=;do congr.
  apply (eq_from_nth witness).
  + have : (k+1) * eta_enc <= lvec * eta_enc by apply StdOrder.IntOrder.ler_wpmul2r; smt(ge0_eta_enc).
    rewrite size_to_list /= size_take 1:/# size_drop 1:/# size_BytesSK eta_encE Hsk_bytes.
    by rewrite ifT //; smt().
  move => i; rewrite size_to_list => ib.
  rewrite get_to_list nth_take 1,2:/# nth_drop 1,2:/#  BytesSK.get_to_list  BytesSK.get_of_list 1:/# get_to_list  initiE 1:/# /= get_of_list 1:/# nth_sub 1:/# /= initiE /#.
seq 0 1 : (#pre /\
    lifts_wpolykvec (kvec_unflatten256 s2{2}) = s2{1} /\
    wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta).
+ wp; ecall{2} (s2_decode_ph (Array_s2_enc.init (fun i => signing_key{2}.[128 + lvec * eta_enc + i]))).
  auto => |> &1 &2 12? rr Hfun Hrng.
  rewrite Hfun tP => k kb.
  rewrite initiE 1:/# /= mapiE 1:/# /=;do congr.
  rewrite s1_bytesE eta_encE BytesSK.of_listK; 1: by rewrite size_to_list /= sk_encE.
  have Hk : (k + 1) * eta_enc <= kvec * eta_enc.
  + by apply StdOrder.IntOrder.ler_wpmul2r; smt(ge0_eta_enc).
  have ? := ge0_eta_enc.
  apply (eq_from_nth witness).
  + by rewrite Array_eta_enc.size_to_list size_take // size_drop 1:/# size_to_list; smt().
  move => i; rewrite Array_eta_enc.size_to_list => ib.
  rewrite Array_eta_enc.get_to_list nth_take 1,2:/# nth_drop 1,2:/# get_to_list.
  rewrite /s2_unflatten KArray.initiE 1:// /= Array_eta_enc.get_of_list 1:// Array_s2_enc.nth_sub.
  + by rewrite /s2_enc; smt().
  by rewrite Array_s2_enc.initiE /=; [rewrite /s2_enc; smt() | congr; ring].
seq 0 1 : (#pre /\
    lifts_wpolykvec (kvec_unflatten256 t0{2}) = t0{1} /\
    wpolykvec_srng (kvec_unflatten256 t0{2}) (dpow-1) dpow /\
    (* |t0|_inf <= 2^(d-1): what bounds c t0 for ML-DSA-65 and ML-DSA-87 *)
    PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 t0{2})) (dpow + 1)).
+ wp; ecall{2} (t0_decode_ph (Array_t0_enc.init (fun i => signing_key{2}.[128 + lvec * eta_enc + kvec * eta_enc + i]))).
  auto => |> &1 &2 14? rr Hfun Hrng.
  split; last first.
  + apply (wpolykvec_infnorm_liftE (dpow + 1)); 1: smt().
    by apply (wpolykvec_srng_widen _ (dpow-1) dpow dpow dpow); smt().
  + rewrite Hfun tP => k kb.
    rewrite initiE 1:/# /= mapiE 1:/# /=;do congr; last 2 by smt().
    rewrite s1_bytesE s2_bytesE (: n * d %/ 8 = 416) // BytesSK.of_listK.
    + by rewrite size_to_list /= sk_encE.
    have Hk : (k + 1) * 416 <= kvec * 416 by smt().
    apply (eq_from_nth witness).
    + by rewrite Array416.size_to_list size_take // size_drop 1:/# size_to_list; smt().
    move => i; rewrite Array416.size_to_list => ib.
    rewrite Array416.get_to_list nth_take 1,2:/# nth_drop 1,2:/# get_to_list.
    rewrite /t0_unflatten KArray.initiE 1:// /= Array416.get_of_list 1:// Array_t0_enc.nth_sub.
    + by rewrite /t0_enc; smt().
    by rewrite Array_t0_enc.initiE /=; [rewrite /t0_enc; smt() | congr; ring].
seq 0 0 : (#{/~leak{2}}pre /\ leak{2} = ipre rho{1}); 1: by auto => /> &1 &2 *; rewrite /ipre.
(* ── doubling of s1, s2, t0 ── *)
seq 0 2 : (#pre /\
    (forall k, 0 <= k < lvec =>
       doubled16_of (lvec_unflatten256 s1_doubled{2}).[k] (lvec_unflatten256 s1{2}).[k])).
+ conseq (_: wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta /\ leak{2} = ipre rho{1} ==>
             (forall k, 0 <= k < lvec =>
               doubled16_of (lvec_unflatten256 s1_doubled{2}).[k] (lvec_unflatten256 s1{2}).[k]) /\
             leak{2} = ipre rho{1});
    1,2: smt().
  while{2} (0 <= i{2} <= lvec /\ wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta /\
            (forall k, 0 <= k < i{2} =>
              doubled16_of (lvec_unflatten256 s1_doubled{2}).[k] (lvec_unflatten256 s1{2}).[k]) /\
            leak{2} = ipre rho{1})
           (lvec - i{2}).
  + move => &m z.
    wp; ecall (polynomial____double_16_ph (Array256.init (fun i_0 => s1.[i * 256 + i_0]))).
    auto => |> &hr Hi0 Hi1 Hs1 Hinv Hc.
    have Heq : (lvec_unflatten256 s1{hr}).[i{hr}] =
               Array256.init (fun i_0 => s1{hr}.[i{hr} * 256 + i_0]).
    + by rewrite -(lvec_slice_eq s1{hr} (i{hr} * 256)) 1,2:/#; congr; smt().
    split.
    + by rewrite -Heq; move: Hs1; rewrite /wpolylvec_srng LArray.allP => H; apply H; smt().
    move => _ r Hr; do split; 1,2,4: smt().
    move => k hk0 hk1.
    rewrite (lvec_unflatten256_writeback_iE s1_doubled{hr} r (i{hr} * 256) k) 1,2:/#.
    case (k = i{hr} * 256 %/ 256) => hk /=; last by apply Hinv; smt().
    by rewrite (_ : k = i{hr}) 1:/# Heq.
  by auto => |> &2 Hs1; split; [smt(gt0_l) | move => i s1d *; smt()].
seq 0 2 : (#pre /\
    (forall k, 0 <= k < kvec =>
       doubled16_of (kvec_unflatten256 s2_doubled{2}).[k] (kvec_unflatten256 s2{2}).[k]) /\
    (forall k, 0 <= k < kvec =>
       doubled32_of (kvec_slice512 t0_doubled{2} k) (kvec_unflatten256 t0{2}).[k])).
+ conseq (_: wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta /\
             wpolykvec_srng (kvec_unflatten256 t0{2}) (dpow - 1) dpow /\ leak{2} = ipre rho{1} ==>
             (forall k, 0 <= k < kvec =>
               doubled16_of (kvec_unflatten256 s2_doubled{2}).[k] (kvec_unflatten256 s2{2}).[k]) /\
             (forall k, 0 <= k < kvec =>
               doubled32_of (kvec_slice512 t0_doubled{2} k) (kvec_unflatten256 t0{2}).[k]) /\
             leak{2} = ipre rho{1});
    1,2: smt().
  while{2} (0 <= i{2} <= kvec /\ wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta /\
            wpolykvec_srng (kvec_unflatten256 t0{2}) (dpow - 1) dpow /\
            (forall k, 0 <= k < i{2} =>
              doubled16_of (kvec_unflatten256 s2_doubled{2}).[k] (kvec_unflatten256 s2{2}).[k]) /\
            (forall k, 0 <= k < i{2} =>
              doubled32_of (kvec_slice512 t0_doubled{2} k) (kvec_unflatten256 t0{2}).[k]) /\
            leak{2} = ipre rho{1})
           (kvec - i{2}).
  + move => &m z.
    wp; ecall (polynomial____double_32_ph (Array256.init (fun i_0 => t0.[i * 256 + i_0]))).
    wp; ecall (polynomial____double_16_ph (Array256.init (fun i_0 => s2.[i * 256 + i_0]))).
    auto => |> &hr Hi0 Hi1 Hs2 Ht0 Hinv2 Hinv3 Hc.
    have Heq2 : (kvec_unflatten256 s2{hr}).[i{hr}] =
                Array256.init (fun i_0 => s2{hr}.[i{hr} * 256 + i_0]).
    + by rewrite -(kvec_slice_eq s2{hr} (i{hr} * 256)) 1,2:/#; congr; smt().
    have Heq3 : (kvec_unflatten256 t0{hr}).[i{hr}] =
                Array256.init (fun i_0 => t0{hr}.[i{hr} * 256 + i_0]).
    + by rewrite -(kvec_slice_eq t0{hr} (i{hr} * 256)) 1,2:/#; congr; smt().
    split.
    + by rewrite -Heq2; move: Hs2; rewrite /wpolykvec_srng KArray.allP => H; apply H; smt().
    move => _ r2 Hr2; split.
    + by rewrite -Heq3; move: Ht0; rewrite /wpolykvec_srng KArray.allP /dpow /= => H; apply H; smt().
    move => _ r3 Hr3 /=.
    do split; 1,2,5: smt().
    + move => k hk0 hk1.
      rewrite (kvec_unflatten256_writeback_iE s2_doubled{hr} r2 (i{hr} * 256) k) 1,2:/#.
      case (k = i{hr} * 256 %/ 256) => hk /=; last by apply Hinv2; smt().
      by rewrite (_ : k = i{hr}) 1:/# Heq2.
    move => k hk0 hk1.
    rewrite (kvec_slice512_writeback_iE t0_doubled{hr} r3 i{hr} k) 1,2:/#.
    case (k = i{hr}) => hk /=; last by apply Hinv3; smt().
    by rewrite hk Heq3.
  + by call polynomial____double_16_ll; auto.
  auto => |> &2 Hs2 Ht0; split; 1: smt(gt0_k).
  by move => i s2d t0d; split => [/#|? ? ? Hd16 Hd32]; split => k *; [apply Hd16 | apply Hd32]; smt().
(* ── Rejection sampling loop + post-loop ──────────────────────────────── *)
seq 3 5 : (leak_inv rho{1} t0h{1} leakage{1} leak{2} /\
liftu_wpolymat (mat_unflatten256 matrix_A{2}) = _A{1} /\
    wpolymat_urng (mat_unflatten256 matrix_A{2}) q /\
    seed_for_mask{2} = Array64.of_list witness (Bytes64.to_list rhopp{1}) /\
    message_representative{2} = Array64.of_list witness (Bytes64.to_list mu{1}) /\
    lifts_wpolylvec (lvec_unflatten256 s1{2}) = s1{1} /\
    lifts_wpolykvec (kvec_unflatten256 s2{2}) = s2{1} /\
    lifts_wpolykvec (kvec_unflatten256 t0{2}) = t0{1} /\
    s1h{1} = PolyLVec.nttv s1{1} /\
    s2h{1} = PolyKVec.nttv s2{1} /\
    t0h{1} = PolyKVec.nttv t0{1} /\
    wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta /\
    wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta /\
    wpolykvec_srng (kvec_unflatten256 t0{2}) (dpow - 1) dpow /\
    PolyKVec.infnorm_lt t0{1} (dpow + 1) /\
    (forall k, 0 <= k < lvec =>
       doubled16_of (lvec_unflatten256 s1_doubled{2}).[k] (lvec_unflatten256 s1{2}).[k]) /\
    (forall k, 0 <= k < kvec =>
       doubled16_of (kvec_unflatten256 s2_doubled{2}).[k] (kvec_unflatten256 s2{2}).[k]) /\
    (forall k, 0 <= k < kvec =>
       doubled32_of (kvec_slice512 t0_doubled{2} k) (kvec_unflatten256 t0{2}).[k]) /\
    W16.to_uint domain_separator_for_mask{2} = kappa{1} * lvec /\
    (kappa_exceeded{2} = one) = (kappa_max <= kappa{1}) /\
    (kappa_exceeded{2} <> one => kappa_exceeded{2} = zero) /\
    (exit_rejection_sampling_loop{2} = zero) = (zh{1} = None /\ ! (kappa_max <= kappa{1})) /\
    (zh{1} = None => (kappa_max <= kappa{1})) /\
    (zh{1} <> None => last_norm_check_result{2} = W64.zero) /\
    (zh{1} = None /\ kappa_max <= kappa{1} => last_norm_check_result{2} = W64.one) /\
    (zh{1} <> None =>
       (ct{1} = BytesCT.init (fun i => commitment_hash{2}.[i]) /\
       lifts_wpolylvec (lvec_unflatten256 signer_response{2}) =  (oget zh{1}).`1 /\
       liftu_wpolykvec (kvec_unflatten256 hint_0{2}) = (oget zh{1}).`2 /\
       wpolykvec_urng (kvec_unflatten256 hint_0{2}) 2 /\
       count_nonzero_coeffs_kvec (liftu_wpolykvec (kvec_unflatten256 hint_0{2})) <= w_hint /\
       wpolylvec_srng (lvec_unflatten256 signer_response{2}) (gamma1-1) gamma1))
); last first.
(* ── Post-loop: the signature, the result and the epilogue of the trace ── *)
+ if {1}; last first.
  (* failure: zh = None /\ kappa_max <= kappa, so last_norm_check_result = W64.one *)
  + rcondf {2} 3; 1: by move => &1; auto => />; smt(W64.to_uint1 W64.to_uint0).
    wp; call {2} signature_zero_ph.
    auto => |> &1 &2 HL *.
    split.
    - have -> : last_norm_check_result{2} = W64.one by smt().
      rewrite wordP => i ib.
      by rewrite minus_one /= /(`<<`) /(`|>>`) /= ib /= sarE initiE 1:/# /= nth_one /#.
    have := leak_inv_final _ _ _ _ None HL; rewrite /= cats0 => <-; smt(cats0).
  (* success: zh <> None, so last_norm_check_result = W64.zero *)
  rcondt {2} 3; 1: by move => &1; auto => /> /#.
  wp; ecall (signature_encode_leak commitment_hash{2} signer_response{2} hint_0{2}).
  auto => |> &1 &2 HL *.
  split; 1: smt().
  move=> 6? sg r Hb He.
  have -> : last_norm_check_result{2} = W64.zero by smt().
  split; 1: by rewrite negb_and; left; rewrite wordP /= minus_one /= /(`<<`) /(`|>>`) /= sarE negb_forall; exists 0 => /=.
  split; 1: by rewrite wordP => i ib; rewrite /(`<<`) /(`|>>`) /= sarE initiE 1:/# /=.
  rewrite -(leak_inv_final _ _ _ _ (Some sg) HL) /= Hb.
  have -> : Array_sig_enc.of_list witness (to_list r) = r by apply Array_sig_enc.to_listK.
  by rewrite -He /epilogue_leak /= -!catA.
(* ── Rejection sampling loop ── *)
while (leak_inv rho{1} t0h{1} leakage{1} leak{2} /\
    0 <= kappa{1} /\
    liftu_wpolymat (mat_unflatten256 matrix_A{2}) = _A{1} /\
    wpolymat_urng (mat_unflatten256 matrix_A{2}) q /\
    seed_for_mask{2} = Array64.of_list witness (Bytes64.to_list rhopp{1}) /\
    message_representative{2} = Array64.of_list witness (Bytes64.to_list mu{1}) /\
    lifts_wpolylvec (lvec_unflatten256 s1{2}) = s1{1} /\
    lifts_wpolykvec (kvec_unflatten256 s2{2}) = s2{1} /\
    lifts_wpolykvec (kvec_unflatten256 t0{2}) = t0{1} /\
    s1h{1} = PolyLVec.nttv s1{1} /\
    s2h{1} = PolyKVec.nttv s2{1} /\
    t0h{1} = PolyKVec.nttv t0{1} /\
    wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta /\
    wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta /\
    wpolykvec_srng (kvec_unflatten256 t0{2}) (dpow - 1) dpow /\
    PolyKVec.infnorm_lt t0{1} (dpow + 1) /\
    (forall k, 0 <= k < lvec =>
       doubled16_of (lvec_unflatten256 s1_doubled{2}).[k] (lvec_unflatten256 s1{2}).[k]) /\
    (forall k, 0 <= k < kvec =>
       doubled16_of (kvec_unflatten256 s2_doubled{2}).[k] (kvec_unflatten256 s2{2}).[k]) /\
    (forall k, 0 <= k < kvec =>
       doubled32_of (kvec_slice512 t0_doubled{2} k) (kvec_unflatten256 t0{2}).[k]) /\
    W16.to_uint domain_separator_for_mask{2} = kappa{1} * lvec /\
    (kappa_exceeded{2} = W64.of_int 1) = (kappa_max <= kappa{1}) /\
    (kappa_exceeded{2} <> W64.of_int 1 => kappa_exceeded{2} = W64.zero) /\
    (exit_rejection_sampling_loop{2} = W64.of_int 0) =
      (zh{1} = None /\ ! (kappa_max <= kappa{1})) /\
    (zh{1} <> None => last_norm_check_result{2} = W64.zero) /\
    (zh{1} = None /\ kappa_max <= kappa{1} => last_norm_check_result{2} = W64.one) /\
    (zh{1} <> None =>
       ct{1} = BytesCT.init (fun i => commitment_hash{2}.[i]) /\
       lifts_wpolylvec (lvec_unflatten256 signer_response{2}) = (oget zh{1}).`1 /\
       liftu_wpolykvec (kvec_unflatten256 hint_0{2}) = (oget zh{1}).`2 /\
       wpolykvec_urng (kvec_unflatten256 hint_0{2}) 2 /\
       count_nonzero_coeffs_kvec (liftu_wpolykvec (kvec_unflatten256 hint_0{2})) <= w_hint /\
       wpolylvec_srng (lvec_unflatten256 signer_response{2}) (gamma1-1) gamma1)); last
         by auto => |>  &1 &2 *; rewrite !W64.to_uint_eq /=; do split; smt(leak_inv0).
 exlim leakage{1}, leak{2} => ls0 li0.
 (* ── Loop body ──────────────────────────────────────────────────────── *)
 seq 1 1 : (#{/~to_uint domain_separator_for_mask{2} = kappa{1} * lvec}pre /\
     lifts_wpolylvec (lvec_unflatten256 mask{2}) = y{1} /\
     wpolylvec_srng (lvec_unflatten256 mask{2}) (gamma1 - 1) gamma1 /\
     W16.to_uint domain_separator_for_mask{2} = (kappa{1} + 1) * lvec).
 + exlim seed_for_mask{2}, domain_separator_for_mask{2} => _seed _dom.
   wp; call (mask_correct _seed _dom).
   auto => |> &1 &2 *; do split.
   + apply Bytes64.tP => k kb.
     + rewrite of_listK; 1: by rewrite Bytes64.size_to_list /=.
       by rewrite Bytes64.to_listK.
   + by smt().
   + (* the 16-bit separator does not wrap: kappa < kappa_max *)
     have Hl := gt0_l.
     have HK1 : (65535 - lvec) %/ lvec * lvec <= 65535 - lvec by apply lez_floor; smt().
     have Hkl : (kappa{1} + 1) * lvec <= kappa_max * lvec.
     + by apply StdOrder.IntOrder.ler_wpmul2r; smt().
     by smt().
   + by move => _ _ _ r _ Hdom; smt().
 sp 3 0.
 seq 0 6 : (#pre /\
     lifts_wpolykvec (kvec_unflatten256 w0{2}) = w0{1} /\
     lifts_wpolykvec (kvec_unflatten256 w1{2}) = w1{1} /\
     wpolykvec_srng (kvec_unflatten256 w0{2}) gamma2 gamma2 /\
     wpolykvec_urng (kvec_unflatten256 w1{2}) ((q-1) %/ (2*gamma2))).
   seq 0 2 : (#pre /\ mask_as_ntt{2} = mask{2}).
   + conseq (_: true ==> mask_as_ntt{2} = mask{2}); 1: smt().
     sp 0 1.
     while{2} (0 <= j{2} <= lpolys_bytes /\ j{2} %% 32 = 0 /\
               (forall i, 0 <= i < j{2} %/ 4 => mask_as_ntt{2}.[i] = mask{2}.[i]))
              (lpolys_bytes - j{2}).
     + move => _ z; auto => |> &hr Hj_lo Hj_hi Hj_mod Hcopied Hguard.
       do split; 1,2,3,5: smt().
       move => i Hi_lo Hi_hi; rewrite Array_lpolys.initiE 1:/# /=.
       rewrite WAE_lpolys_bytes.get32_set256_direct_eq 1..5:/#.
       case (j{hr} %/ 4 <= i < j{hr} %/ 4 + 8) => Hi_region.
       + rewrite WAE_lpolys_bytes.get256_direct_init32_bits32 1..4:/# /= /#.
       rewrite WAE_lpolys_bytes.get32_init32 1,2:/# /=; apply Hcopied; smt().
     skip; move => &1 &2 Hj0; split; 1: smt().
     move => j_R mask_as_ntt_R; split; 1: smt().
     move => Hguard_neg [# Hj_lo Hj_hi Hj_mod Hcopied].
     apply Array_lpolys.tP => k Hk; apply Hcopied; smt().
   wp; ecall{2} (column_vector____decompose_ph w{2}).
   wp; ecall{2} (column_vector__invert_ntt_montgomery_ph w{2}).
   wp; ecall{2} (row_vector____multiply_with_matrix_A_ph matrix_A{2} mask_as_ntt{2}).
   wp; ecall{2} (row_vector__ntt_ph mask_as_ntt{2}).
   auto => |> &1 &2 *.
   have Hbound := invntt_obound_add_eta_le.
   split; first by apply wpolylvec_srng_ntt_irng;
     apply (wpolylvec_srng_widen _ (gamma1-1) gamma1 (q-1) (q-1)); smt(gamma1_cases).
   move => _ result Hntt_eq Hntt_orng.
   move => _ result0 Hmul_eq Hmul_srng.
   split; first by apply wpolykvec_bmul_orng_intt_irng.
   move => _ result2 Hinvntt_eq Hinvntt_srng.
   split;
     first by apply (wpolykvec_srng_widen _ invntt_obound invntt_obound (q-1) (q-1)); smt().
   move => _ result4 Hw0_eq Hw1_eq Hw0_srng Hw1_urng.
   have Hreachable : lifts_wpolykvec (kvec_unflatten256 result2) =
                     invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2}))
                                         (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))).
   + by rewrite Hinvntt_eq Hmul_eq Hntt_eq.
   have Hw1_lifts : lifts_wpolykvec (kvec_unflatten256 result4.`2) =
                    liftu_wpolykvec (kvec_unflatten256 result4.`2).
   + apply wpolykvec_urng_lifts_eq_liftu;
     apply (wpolykvec_urng_widen _ ((q-1) %/ (2*gamma2)) q); smt(gamma2_cases).
   by rewrite Hw0_eq Hw1_lifts Hw1_eq Hreachable.
 (* ── the commitment, its hash (declassified) and the challenge ── *)
 seq 4 4 : (#{/~leakage{1}}{/~leak{2}}pre /\
     leak_inv rho{1} t0h{1} ls0 li0 /\
     ct{1} = BytesCT.init (fun i => commitment_hash{2}.[i]) /\
     lifts_wpoly verifier_challenge{2} = c{1} /\
     wpoly_srng 1 1 verifier_challenge{2} /\
     l1 c{1} = tau /\
     leakage{1} = ls0 ++ ctilde_leak ct{1} ++ (sampleInBall ct{1}).`2 /\
     leak{2} = li0 ++ [Leak_arrW8 (to_list commitment_hash{2})]).
 + seq 0 1 : (#pre /\ BytesW1.of_list (to_list commitment_encoded{2}) = w1Encode w1{1}); last first.
   + inline {1} SIB_RO(MLDSA_XOF_SIB).get.
     sp 3 0.
     wp; ecall{2} (sample____challengeP commitment_hash{2}).
     wp; ecall{2} (derive_commitment_hash_ph message_representative{2} commitment_encoded{2}).
     ecall{1} (SampleInBall_correct ct1{1}).
     auto => |> &1 &2.
     move => 21? Henc r2 Hr2 Hr2b.
     rewrite /= -Henc.
     move: Hr2; rewrite Array64.of_listK 1:Bytes64.size_to_list // Bytes64.to_listK => Hr2.
     split; 1: by have := ct_rt (H_ct mu{1} (BytesW1.of_list (to_list commitment_encoded{2}))); smt().
     have Hc2 := ct_rt2 (H_ct mu{1} (BytesW1.of_list (to_list commitment_encoded{2}))).
     split; 1: by smt().
     by smt(sampleInBall_l1).
   (* commitment_encode bridge, polynomial by polynomial against w1Encode *)
   wp; ecall{2} (commitment_encode_ph w1{2}).
   auto => |> &1 &2 22? result1 Hunflat.
   rewrite /w1Encode.
   have Hw1eq : liftu_wpolykvec (kvec_unflatten256 w1{2}) =
                lifts_wpolykvec (kvec_unflatten256 w1{2}).
   + rewrite eq_sym; apply wpolykvec_urng_lifts_eq_liftu.
     apply (wpolykvec_urng_widen _ (8380416 %/ (2 * gamma2)) q); smt(gamma2_cases).
   apply BytesW1.tP => k kb.
   rewrite !BytesW1.get_of_list 1,2:/# get_to_list (w1_unflatteniE result1 k) 1:/# Hunflat.
   have Hk : 0 <= k < kvec * w1_enc by move: kb; rewrite -w1vec_encE /w1vec_enc.
   have [Hq Hr] := blk_idx kvec w1_enc k gt0_w1_enc Hk.
   have Hhb : 1 <= hb_range - 1 by rewrite /hb_range; smt(gamma2_cases).
   have Hsz : forall p, size (SimpleBitPack p (hb_range - 1)) = w1_enc.
   + by move=> p; rewrite size_SimpleBitPack // ilog_w1 w1_encE.
   rewrite KArray.mapiE // /= Array_w1_enc.get_of_list ?Hsz //.
   rewrite (BitChunking.nth_flatten witness w1_enc).
   + by rewrite allP => s /mapP [wi [_ ->]] /=; rewrite Hsz.
   rewrite (nth_map witness); 1: by rewrite size_mkseq; smt(gt0_k).
   by rewrite nth_mkseq //= Hw1eq /#.
 sp 1 0.
 (* the positions of the non-zero coefficients of c (time domain) *)
 seq 0 1 : (#pre /\
     challenge_shape (lifts_wpoly verifier_challenge{2}) /\
     positions_of challenge_positions{2} (lifts_wpoly verifier_challenge{2})).
 + wp; ecall{2} (polynomial____challenge_positions_ph verifier_challenge{2}).
   auto => |> &1 &2 *.
   by apply challenge_shape_of_l1 => /#.
 seq 5 0 : (#{/~leakage{1}}pre /\ cs1{1} = invnttv (ntt_smul ch{1} s1h{1}) /\
            z{1} = y{1} + cs1{1} /\ zf{1} = zfail_idx z{1} /\
            leakage{1} = ls0 ++ ctilde_leak ct{1} ++ (sampleInBall ct{1}).`2 ++ poly_leak ch{1} ++
                         Leakage.oileak zf{1}); 1: by auto => />.

 (* Jasmin pure: infinity_norm_check_result <- 0 *)
 sp 0 1.

 (* ── b1: z norm check ── *)
 seq 0 2 : (#{~infinity_norm_check_result{2} = W64.zero}{/~leak{2}}pre /\
     (infinity_norm_check_result{2} = W64.zero \/ infinity_norm_check_result{2} = W64.one) /\
     (infinity_norm_check_result{2} = W64.zero <=> PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta)) /\
     (PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) =>
        wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 signer_response{2}) /\
        lifts_wpolylvec (lvec_unflatten256 signer_response{2}) = (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) /\
        wpolylvec_srng (lvec_unflatten256 signer_response{2}) (gamma1 - 1) gamma1) /\
     infinity_norm_check_result{2} = flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) /\
     leak{2} = li0 ++ [Leak_arrW8 (to_list commitment_hash{2})] ++ flags_leak W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) lvec).
 + wp; ecall{2} (__compute_z_and_check_norm_ph
              s1_doubled{2} s1{2} verifier_challenge{2} challenge_positions{2}
              mask{2} signer_response{2} W64.zero).
   auto => |> &1 &2 *.
   split; 1: smt().
   split; 2: smt().
   apply flag_outE; 1,2: smt().
   by rewrite zfail_idx_None /zspec; smt().

 (* ── b2: w0 - c s2 norm check (only once z passed) ─────────────────── *)
 seq 0 2 : (#{~(infinity_norm_check_result{2} = W64.zero <=> PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta))}{~infinity_norm_check_result{2} = flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))}{/~leak{2}}pre /\
     (infinity_norm_check_result{2} = W64.zero <=>
        PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta)) /\
     (PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta) =>
        wpolykvec_infnorm_lt (gamma2 - Beta) (kvec_unflatten256 w0_minus_cs2{2}) /\
        lifts_wpolykvec (kvec_unflatten256 w0_minus_cs2{2}) = (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})))) /\
     infinity_norm_check_result{2} = flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) /\
     leak{2} = li0 ++ [Leak_arrW8 (to_list commitment_hash{2})] ++ flags_leak W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) lvec ++ flags_leak (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) kvec).
 + wp; ecall{2} (__apply_cs2_and_check_norm_ph
              w0_minus_cs2{2} w0{2} s2_doubled{2} s2{2} verifier_challenge{2}
              challenge_positions{2} infinity_norm_check_result{2}).
   auto => |> &1 &2 *.
   split; 1: smt().
   split; 1: smt().
   split; 2: smt().
   apply flag_outE; [smt() | smt(flag_out01) | ].
   by rewrite r0fail_idx_None /r0spec; smt().

 (* ── b3: c t0, a public computation: added to w0 - c s2 in every case,
       its norm tested only when the test is compiled (ML-DSA-44) ────── *)
 seq 0 1 : (#pre /\
     (ct0_norm_check_result{2} = W64.zero \/ ct0_norm_check_result{2} = W64.one) /\
     (!(PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta)) =>
        ct0_norm_check_result{2} = W64.zero) /\
     (PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta) =>
        (ct0_norm_check_result{2} = W64.zero <=> (tau * 4096 < gamma2 \/ PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)) /\
        lifts_wpolykvec (kvec_unflatten256 w0_minus_cs2_plus_ct0{2}) = (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) + (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) /\
        (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2 =>
           wpolykvec_srng (kvec_unflatten256 w0_minus_cs2_plus_ct0{2}) (2*gamma2 - Beta - 2) (2*gamma2 - Beta - 2)))).
 + wp; ecall{2} (__apply_ct0_and_check_norm_ph
              w0_minus_cs2_plus_ct0{2} w0_minus_cs2{2} t0_doubled{2} t0{2}
              verifier_challenge{2} challenge_positions{2} infinity_norm_check_result{2}).
   by auto => |> &1 &2 *; smt(cats0).

 (* ── b3': the c t0 flag joins the result before the hint test when the
       test is compiled (ML-DSA-44); otherwise ||c t0||_inf < gamma2 holds
       by the l1 bound. The flag is now 0 exactly when z, w0 - c s2 and
       c t0 passed ──────────────────────────────────────────────────── *)
 seq 0 1 : (#{/~infinity_norm_check_result{2}}pre /\
     (infinity_norm_check_result{2} = W64.zero \/ infinity_norm_check_result{2} = W64.one) /\
     (infinity_norm_check_result{2} = W64.zero <=> PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta) /\ PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2) /\
     infinity_norm_check_result{2} = hint_in (flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}))) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)).
 + if{2}; auto => |> &1 &2 *.
   (* the compile-time guard of the c t0 test, as the model states it *)
   + have Hgq : (8380416 %/ gamma2_div <= tau * (1 `<<` 12)) = (gamma2 <= tau * 4096)
       by rewrite /gamma2 /(`<<`) /=.
     by smt(W64.or0w W64.orw0 W64.orwK).
   have Hgq : (8380416 %/ gamma2_div <= tau * (1 `<<` 12)) = (gamma2 <= tau * 4096)
     by rewrite /gamma2 /(`<<`) /=.
   (* ||c t0||_inf <= tau 2^(d-1) < gamma2 when the test is not compiled *)
   have Hct0 : PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2.
   + apply (infnorm_lt_le _ (tau * dpow + 1)); 1: by rewrite /dpow /#.
     by apply (smul_norm_bound (lifts_wpoly verifier_challenge{2}) _ dpow); smt().
   by smt().

 (* ── b4: hint (only once z, w0 - c s2 and c t0 passed: the flag is then 0,
       so the range of w0 - c s2 + c t0 is known) ─────────────────────── *)
 seq 0 3 : (#{/~infinity_norm_check_result{2}}{/~leak{2}}pre /\
     (infinity_norm_check_result{2} = W64.zero \/ infinity_norm_check_result{2} = W64.one) /\
     (infinity_norm_check_result{2} = W64.zero <=>
        PolyLVec.infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + PolyLVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ PolyKVec.infnorm_lt (lifts_wpolykvec (kvec_unflatten256 w0{2}) - PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta) /\ PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2 /\
        PolyKVec.hammw (MakeHintImpl (lifts_wpolykvec (kvec_unflatten256 w1{2})) (lifts_wpolykvec (kvec_unflatten256 w0_minus_cs2_plus_ct0{2}))) w_hint) /\
     (infinity_norm_check_result{2} = W64.zero =>
        liftu_wpolykvec (kvec_unflatten256 hint_0{2}) = MakeHintImpl (lifts_wpolykvec (kvec_unflatten256 w1{2})) (lifts_wpolykvec (kvec_unflatten256 w0_minus_cs2_plus_ct0{2})) /\
        wpolykvec_urng (kvec_unflatten256 hint_0{2}) 2) /\
     Leak_W64 infinity_norm_check_result{2} = Leak_W64 (flag_out (hint_in (flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}))) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2}))) /\
     leak{2} = li0 ++ [Leak_arrW8 (to_list commitment_hash{2})] ++ flags_leak W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) lvec ++ flags_leak (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) kvec ++ flags_leak (hint_in (flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}))) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) kvec).
 + wp; ecall{2} (__make_hint_vector_ph
                   w0_minus_cs2_plus_ct0{2} w1{2} hint_0{2} infinity_norm_check_result{2}).
   auto => |> &1 &2 *.
   split; 1: smt().
   move=> Hpre r H1 H2 H3 H4 H5.
   split; 1: smt().
   split; 1: smt().
   split; 2: by rewrite H5.
   congr; apply flag_outE; 1: smt().
   - by rewrite /hint_in; smt(flag_out01).
   by rewrite H3 hintfail_idx_None /hspec.

 (* the declassification of the flag of the iteration *)
 seq 0 1 : (#{/~leak{2}}pre /\ leak{2} = li0 ++ [Leak_arrW8 (Array_ctilde.to_list commitment_hash{2})] ++ flags_leak W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) lvec ++ flags_leak (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) kvec ++ flags_leak (hint_in (flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}))) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) kvec ++ [Leak_W64 (flag_out (hint_in (flag_out (flag_out W64.zero (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}))) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}))) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})))]).
 + by auto => /> &1 &2 *; rewrite -!catA; smt().
 (* ── End of the iteration ─────────────────────────────────────────── *)
 auto => |> &1 &2 *.
 (* Instantiate the kappa-counter machine-arithmetic helper. *)
 have Hkbu :=
   kappa_bit_update kappa{1} kappa_exceeded{2} domain_separator_for_mask{2}
     _ Hkappa_max _ _ _; 1..4: smt().
 move: Hkbu => /= [Hkappa_R_one Hkappa_R_dicho].
 (* the products of the specification, in the time domain *)
 rewrite !PolyLVec.invnttv_ntt_smul !PolyKVec.invnttv_ntt_smul.
 (* the facts of the tests, named *)
 have HFbit : infinity_norm_check_result{2} = zero \/ infinity_norm_check_result{2} = one by smt().
 have HF : infinity_norm_check_result{2} = zero <=>
    infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) /\ infnorm_lt (polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2}))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) (gamma2 - Beta) /\ infnorm_lt (psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2 /\ hammw (MakeHintImpl (polykvec_HighBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) (polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2}))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2})))) w_hint by smt().
 have HFhint : infinity_norm_check_result{2} = zero =>
    liftu_wpolykvec (kvec_unflatten256 hint_0{2}) = MakeHintImpl (polykvec_HighBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) (polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2}))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) /\
    wpolykvec_urng (kvec_unflatten256 hint_0{2}) 2 by smt().
 have Hzf : infnorm_lt (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) (gamma1 - Beta) =>
    lifts_wpolylvec (lvec_unflatten256 signer_response{2}) =
      lifts_wpolylvec (lvec_unflatten256 mask{2}) +
      psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2})) /\
    wpolylvec_srng (lvec_unflatten256 signer_response{2}) (gamma1 - 1) gamma1 by smt().
 (* the cascades of the spec pass exactly when the plain tests pass *)
 rewrite !zfail_idx_None !r0fail_idx_None !hintfail_idx_None.
 split.
 + move => Hzok; split.
   + move => Hr0ok; split.
     + (* accepted iteration *)
       move => Hct0ok Hhok.
       have HF0 : infinity_norm_check_result{2} = zero by smt().
       rewrite HF0 /=.
       split; first split.
       - apply (final_leak _ _ ls0 li0 (BytesCT.init (fun i => commitment_hash{2}.[i])) commitment_hash{2} (ntt (lifts_wpoly verifier_challenge{2})) (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)).
         + done.
         + by apply ct_rt3.
         + by rewrite /ct0_ok PolyKVec.invnttv_ntt_smul.
         + by apply ge0o_zfail.
         + by move=> _; apply ge0o_r0fail.
         + by move=> _ _; apply ge0o_hintfail.
         + have Ez : zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}) = None by rewrite /zspec zfail_idx_None.
           have Er : r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}) = None by rewrite /r0spec r0fail_idx_None; smt().
           rewrite /spec_iter /spec_trace /= Ez Er /=.
           rewrite (_ : zfail_idx (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) = None) 1:zfail_idx_None //.
           rewrite (_ : r0fail_idx ((polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) = None) 1:r0fail_idx_None //.
           rewrite (_ : hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2}) = hintfail_idx (MakeHintImpl (polykvec_HighBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) ((polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))))); 1: by rewrite /hspec; congr; congr; smt().
           by rewrite -!catA.
         + done.
       - do split; smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
       - smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
     + (* z and w0 - c s2 passed, c t0 or the hint failed *)
       move => Hn.
       have HF1 : infinity_norm_check_result{2} = one by smt().
       rewrite HF1 /=.
       split; first split.
       - apply (final_leak _ _ ls0 li0 (BytesCT.init (fun i => commitment_hash{2}.[i])) commitment_hash{2} (ntt (lifts_wpoly verifier_challenge{2})) (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)).
         + done.
         + by apply ct_rt3.
         + by rewrite /ct0_ok PolyKVec.invnttv_ntt_smul.
         + by apply ge0o_zfail.
         + by move=> _; apply ge0o_r0fail.
         + by move=> _ _; apply ge0o_hintfail.
         + have Ez : zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}) = None by rewrite /zspec zfail_idx_None.
           have Er : r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}) = None by rewrite /r0spec r0fail_idx_None; smt().
           rewrite /spec_iter /spec_trace /= Ez Er /=.
           rewrite (_ : zfail_idx (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) = None) 1:zfail_idx_None //.
           rewrite (_ : r0fail_idx ((polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2}))) = None) 1:r0fail_idx_None //.
           rewrite (_ : hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2}) = hintfail_idx (MakeHintImpl (polykvec_HighBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) ((polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))))); 1: by rewrite /hspec; congr; congr; smt().
           by rewrite -!catA.
         + done.
       - do split; smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
       - smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
   + (* z passed, w0 - c s2 failed *)
     move => Hnr0.
     have HF1 : infinity_norm_check_result{2} = one by smt().
     rewrite HF1 /=.
     split; first split.
     - apply (final_leak _ _ ls0 li0 (BytesCT.init (fun i => commitment_hash{2}.[i])) commitment_hash{2} (ntt (lifts_wpoly verifier_challenge{2})) (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)).
       + done.
       + by apply ct_rt3.
       + by rewrite /ct0_ok PolyKVec.invnttv_ntt_smul.
       + by apply ge0o_zfail.
       + by move=> _; apply ge0o_r0fail.
       + by move=> _ _; apply ge0o_hintfail.
       + have Ez : zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}) = None by rewrite /zspec zfail_idx_None.
         have Er : r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}) <> None by rewrite /r0spec r0fail_idx_None; smt().
         rewrite /spec_iter /spec_trace /= Ez Er /=.
         rewrite (_ : zfail_idx (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2}))) = None) 1:zfail_idx_None //.
         rewrite (_ : r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2}) = r0fail_idx ((polykvec_LowBits (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 matrix_A{2})) (nttv (lifts_wpolylvec (lvec_unflatten256 mask{2})))))) - psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 s2{2})))); 1: by rewrite /r0spec; congr; smt().
         by rewrite -!catA.
       + done.
     - do split; smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
     - smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
 + (* z failed *)
   move => Hnz.
   have HF1 : infinity_norm_check_result{2} = one by smt().
   rewrite HF1 /=.
   split; first split.
   - apply (final_leak _ _ ls0 li0 (BytesCT.init (fun i => commitment_hash{2}.[i])) commitment_hash{2} (ntt (lifts_wpoly verifier_challenge{2})) (zfail_idx (zspec mask{2} s1{2} verifier_challenge{2})) (r0fail_idx (r0spec w0{2} s2{2} verifier_challenge{2})) (hintfail_idx (hspec w0_minus_cs2_plus_ct0{2} w1{2})) (PolyKVec.infnorm_lt (PolyKVec.psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolykvec (kvec_unflatten256 t0{2}))) gamma2)).
     + done.
     + by apply ct_rt3.
     + by rewrite /ct0_ok PolyKVec.invnttv_ntt_smul.
     + by apply ge0o_zfail.
     + by move=> _; apply ge0o_r0fail.
     + by move=> _ _; apply ge0o_hintfail.
     + have Ez : zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}) <> None by rewrite /zspec zfail_idx_None.
       rewrite /spec_iter /spec_trace /= Ez /=.
       rewrite (_ : zfail_idx (zspec mask{2} s1{2} verifier_challenge{2}) = zfail_idx (lifts_wpolylvec (lvec_unflatten256 mask{2}) + psmul (lifts_wpoly verifier_challenge{2}) (lifts_wpolylvec (lvec_unflatten256 s1{2})))) 1:/zspec //.
       by rewrite -!catA.
     + done.
   - do split; smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
   - smt(or64_ne0 W64.to_uint_eq W64.to_uint0 W64.to_uint1 W64.xorwK W64.xorw0 W64.xor0w W64.or0w W64.orw0 W64.orwK hammw_count_nonzero).
qed.


(* ==================================================================== *)
(* The signing procedure, correctness and trace in one equivalence      *)
(* with sign_derand                                                     *)
(* ==================================================================== *)
lemma sign_internal_correct _m :
    kappa_max = (65535 - lvec) %/ lvec =>
    equiv [ MLDSA(MLDSA_XOFA, MLDSA_XOFS, MLDSA_XOF_SIB, SIB_RO).sign_derand
            ~ M.__sign_internal :
       Glob.mem{2} = _m
    /\ sk{1} = BytesSK.of_list (to_list signing_key{2})
    /\ rnd_to_list coins{1} = to_list randomness{2}
    /\ 0 <= context_size{2} <= 255
    /\ 0 <= message_size{2}
    /\ 0 <= context_pointer{2} /\ context_pointer{2} + context_size{2} < W64.modulus
    /\ message_pointer{2} + message_size{2} < W64.modulus
    /\ m{1} = [W8.zero; W8.of_int context_size{2}]
              ++ memread _m context_pointer{2} context_size{2}
              ++ memread _m message_pointer{2} message_size{2}
    /\ valid_s1_bytes (Array_s1_enc.init (fun i => signing_key{2}.[128 + i]))
    /\ valid_s2_bytes (Array_s2_enc.init (fun i => signing_key{2}.[128 + lvec * eta_enc + i]))
       ==>
       Glob.mem{2} = _m
    /\ (res{1}.`1 = None <=> res{2}.`3 = -W64.one /\ res{2}.`2 = Array_sig_enc.create W8.zero)
    /\ (res{1}.`1 <> None =>
          BytesSig.to_list (oget res{1}.`1) = to_list res{2}.`2 /\
          res{2}.`3 = W64.zero)
    /\ res{2}.`1 = sign_leak res{1}.`2 res{1}.`1 ].
proof.
move=> Hkappa_max; proc*.
transitivity {1} { r <@ MLDSA(MLDSA_XOFA, MLDSA_XOFS, MLDSA_XOF_SIB, SIB_RO).sign_eager(sk, m, coins); }
    (={sk, m, coins, glob MLDSA_XOFA, glob MLDSA_XOFS, glob MLDSA_XOF_SIB, glob SIB_RO}
     /\ valid_sk_s2 sk{1} ==> ={r})
    (       Glob.mem{2} = _m
    /\ sk{1} = BytesSK.of_list (to_list signing_key{2})
    /\ rnd_to_list coins{1} = to_list randomness{2}
    /\ 0 <= context_size{2} <= 255
    /\ 0 <= message_size{2}
    /\ 0 <= context_pointer{2} /\ context_pointer{2} + context_size{2} < W64.modulus
    /\ message_pointer{2} + message_size{2} < W64.modulus
    /\ m{1} = [W8.zero; W8.of_int context_size{2}]
              ++ memread _m context_pointer{2} context_size{2}
              ++ memread _m message_pointer{2} message_size{2}
    /\ valid_s1_bytes (Array_s1_enc.init (fun i => signing_key{2}.[128 + i]))
    /\ valid_s2_bytes (Array_s2_enc.init (fun i => signing_key{2}.[128 + lvec * eta_enc + i]))
       ==>
       Glob.mem{2} = _m
    /\ (r{1}.`1 = None <=> r{2}.`3 = -W64.one /\ r{2}.`2 = Array_sig_enc.create W8.zero)
    /\ (r{1}.`1 <> None =>
          BytesSig.to_list (oget r{1}.`1) = to_list r{2}.`2 /\
          r{2}.`3 = W64.zero)
    /\ r{2}.`1 = sign_leak r{1}.`2 r{1}.`1).
+ auto => /> &1 &2 8? H.
  exists (XOFA_state.pos{1}) (XOFA_state.seed{1}) XOFSIB_state.pos{1} XOFSIB_state.seed{1}.
  exists XOFS_state.pos{1} XOFS_state.seed{1}.
  exists coins{1} (zero :: W8.of_int context_size{2} :: (memread _m context_pointer{2} context_size{2} ++ memread _m message_pointer{2} message_size{2})).
  exists (BytesSK.of_list (to_list signing_key{2})).
  simplify; split; last by smt().
  by apply s2_valid_commutes => /#.
+ smt().
+ by call sign_eager_equiv; auto.
by call (sign_eager_correct _m Hkappa_max); auto.
qed.

end SignT.
