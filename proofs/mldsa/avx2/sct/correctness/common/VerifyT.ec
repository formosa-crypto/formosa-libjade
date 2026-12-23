require import AllCore List IntDiv RealExp.
from Jasmin require import JModel_x86 JLeakage.
from Spec require import GFq Rq Parameters MLDSA_W32_Rep.
from JazzEC require import Array2 Array32 Array64 Array256.
require import BitEncoding JWordList.
require BaseT PreludeT PolynomialT CommonNttT CommonModularT CommonInvertNttT RoundingT.
require RowVectorT MatrixAT ChallengeT SignatureT CommitmentT T1T HashingT.

abstract theory VerifyT.

clone import BaseT.BaseT as B.
import S R MLDSAParams.
clone import PreludeT.PreludeT as PR with theory B <- B.
clone import PolynomialT.PolynomialT as PL with theory B <- B.
clone import CommonNttT.CommonNttT as CN with theory B <- B.
clone import CommonModularT.CommonModularT as CM with theory B <- B.
clone import CommonInvertNttT.CommonInvertNttT as CI with theory B <- B.
clone import RoundingT.RoundingT as RD with theory B <- B.
clone import RowVectorT.RowVectorT as RV with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CM <- CM.
clone import MatrixAT.MatrixAT as MA with theory B <- B, theory PR <- PR.
clone import ChallengeT.ChallengeT as CH with theory B <- B.
clone import SignatureT.SignatureT as SG with theory B <- B, theory PR <- PR.
clone import CommitmentT.CommitmentT as CMT with theory B <- B, theory PR <- PR.
clone import T1T.T1T as T1 with theory B <- B, theory PR <- PR.
clone import HashingT.HashingT as HS with theory B <- B.
import CR.

import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq.
import Array_ctilde Array_pk_enc Array_sig_enc Array_t1_enc Array_w1vec_enc Array_kpolys.
import BitChunking.

(* the bytes 16 k + i of two hashes agree for the first n blocks *)
op lane_eq (l r : W8.t Array_ctilde.t) (n i : int) =
  forall k, 0 <= k < n => l.[16 * k + i] = r.[16 * k + i].

lemma get128_ctildeE (a : W8.t Array_ctilde.t) (o i : int) :
  0 <= o => o + 16 <= ctilde => 0 <= i < 16 =>
  WArray_ctilde.get128_direct (WArray_ctilde.init8 (fun j => a.[j])) o \bits8 i = a.[o + i].
proof.
move=> ho hoc hi; rewrite /WArray_ctilde.get128_direct W16u8.pack16bE // initiE //=.
by rewrite /WArray_ctilde.init8 WArray_ctilde.initiE 1:/#.
qed.

lemma VPCMPEQ_16u8_bitsE (x y : W128.t) (i : int) : 0 <= i < 16 =>
  VPCMPEQ_16u8 x y \bits8 i = if x \bits8 i = y \bits8 i then W8.onew else W8.zero.
proof.
move=> hi; rewrite /VPCMPEQ_16u8 W16u8.map2bE // /wcmp /=.
move: (x \bits8 i) (y \bits8 i) => a b; case: (a = b) => [-> /=|hne].
- by apply W8.to_uint_eq; rewrite W8.of_uintK W8.to_uint_onew.
rewrite ifF // /W8.to_sint /W8.smod /=.
by have := W8.to_uint_eq a b; have := W8.to_uint_cmp a; have := W8.to_uint_cmp b; smt().
qed.

lemma movemask_onesE (v : W128.t) :
  (forall i, 0 <= i < 16 => v \bits8 i = W8.onew \/ v \bits8 i = W8.zero) =>
  (zeroextu64 (MOVEMASK_16u8 v) = W64.of_int 65535 <=>
   forall i, 0 <= i < 16 => v \bits8 i = W8.onew).
proof.
move=> hv; rewrite /MOVEMASK_16u8 /=.
pose l := [msb (v \bits8 0); msb (v \bits8 1); msb (v \bits8 2); msb (v \bits8 3);
  msb (v \bits8 4); msb (v \bits8 5); msb (v \bits8 6); msb (v \bits8 7); msb (v \bits8 8);
  msb (v \bits8 9); msb (v \bits8 10); msb (v \bits8 11); msb (v \bits8 12);
  msb (v \bits8 13); msb (v \bits8 14); msb (v \bits8 15)].
have hl : forall i, 0 <= i < 16 => nth false l i = msb (v \bits8 i).
- move=> i hi; have : i \in iota_ 0 16 by rewrite mem_iota /#.
  by rewrite -iotaredE /= => -[|[|[|[|[|[|[|[|[|[|[|[|[|[|[|]]]]]]]]]]]]]]] ->.
have hsz : size l = 16 by done.
have -> : W32.bits2w l = W32.bits2w (l ++ nseq 16 false).
- apply W32.wordP => j hj; rewrite !W32.get_bits2w // nth_cat hsz.
  by case: (j < 16) => hj16 //; rewrite nth_nseq_if /= nth_default /#.
rewrite W64.to_uint_eq to_uint_zeroextu64 W32.to_uintE W32.bits2wK.
- by rewrite size_cat hsz size_nseq.
rewrite -bs2int_pad W64.of_uintK /=.
have hall : BS2Int.bs2int (nseq 16 true) = 65535.
- by have := BS2Int.bs2int_cat_nseq_true_false 16 16 _ => //=; rewrite nseq0 cats0.
have -> : BS2Int.bs2int l = 65535 <=> l = nseq 16 true.
- split => [h|->] //; rewrite -(BS2Int.bs2intK l) hsz h -hall.
  by have := BS2Int.bs2intK (nseq 16 true); rewrite size_nseq.
have m1 : W8.msb W8.onew by rewrite /W8.msb W8.to_uint_onew.
have m0 : !W8.msb W8.zero by rewrite /W8.msb W8.to_uint0.
split => [h i hi | h].
- by have := hl i hi; rewrite h nth_nseq //=; case: (hv i hi) => // ->.
apply (eq_from_nth false); 1: by rewrite size_nseq.
by move=> i hi; rewrite hl 1:/# h 1:/# nth_nseq 1:/# m1.
qed.

(* ================================================================== *)
(* reconstruct_signer_commitment                                       *)
(* Reconstructs w1' = UseHint(h, A*z - c*t1*2^d) for each of the kvec rows. *)
(* Per-component loop body:                                            *)
(*   t1_decode → shift_left → NTT → pmmar(c,t1) →                    *)
(*   subtract_to_intt_range(az, ct1) → invNTT → use_hints →          *)
(*   write back                                                        *)
(* Then commitment_encode on the result.                               *)
(* Spec: w1Encode(UseHint(h, Az - c*NTT^{-1}(NTT(t1*2^d)*chat)))    *)
(* ================================================================== *)

lemma reconstruct_signer_commitment_ll :
    islossless M.reconstruct_signer_commitment.
proof.
proc.
wp; call commitment____encode_ll.
while (0 <= i <= kvec) (kvec - i); last by auto => />; smt(gt0_k).
move => *; wp.
call polynomial__use_hints_ll; wp.
call polynomial__invert_ntt_montgomery_ll.
call polynomial__subtract_to_intt_range_ll; wp.
call polynomial__pointwise_montgomery_multiply_and_reduce_ll.
call polynomial__ntt_ll.
call polynomial____shift_coefficients_left_ll.
call t1__decode_polynomial_ll.
by auto => /#.
qed.

(* Spec-level t1 polykvec obtained from the t1_encoded bytes (kvec chunks of 320 bytes, *)
(* each decoded via SimpleBitUnpack with range 2^(q_bits-d)-1 = 1023 = b_t1).        *)
op t1_from_t1enc (_t1enc : W8.t Array_t1_enc.t) : polykvec =
   KArray.init (fun i =>
      SimpleBitUnpack
        (take ((n * (q_bits - d)) %/ 8)
              (drop (((n * (q_bits - d)) %/ 8) * i) (to_list _t1enc)))
        (2^(q_bits - d) - 1)).

(* The reconstructed signer commitment at the spec level: the wapprox that the proc *)
(* computes internally, reused by the verify proof after algebra bridging.           *)
(* _az is row_vector____multiply_with_matrix_A's output, a sum of Montgomery         *)
(* products: it is read in Montgomery form (liftm), as invert_ntt consumes it.       *)
op signer_commitment_spec
     (_t1enc : W8.t Array_t1_enc.t) (_ch : W32.t Array256.t) (_az : W32.t Array_kpolys.t)
   : polykvec =
   invnttv (liftm_wpolykvec (kvec_unflatten256 _az)
             - ntt_smul (lifts_wpoly _ch)
                        (nttv (smul (t1_from_t1enc _t1enc) (incoeff (2^d))))).

lemma reconstruct_signer_commitment_correct
      (_t1enc : W8.t Array_t1_enc.t) (_ch : W32.t Array256.t)
      (_az : W32.t Array_kpolys.t) (_hints : W32.t Array_kpolys.t) :
    hoare [ M.reconstruct_signer_commitment :
        t1_encoded = _t1enc /\ challenge_as_ntt = _ch /\
        a_times_signer_response = _az /\ hints = _hints /\
        wpoly_ntt_orng _ch /\
        wpolykvec_urng (kvec_unflatten256 _hints) 2 /\
        (* _az is the output of row_vector____multiply_with_matrix_A, in (-q, q) *)
        wpolykvec_srng (kvec_unflatten256 _az) (q-1) (q-1)
        ==>
        BytesW1.of_list (to_list res) =
          w1Encode (UseHint (liftu_wpolykvec (kvec_unflatten256 _hints))
                            (signer_commitment_spec _t1enc _ch _az))
    ].
proof.
proc => /=.
(* Post-loop: commitment____encode produces res from commitment.                       *)
(* commitment_encode's pre requires wpolykvec_urng _ b_w1 (values in [0..b_w1-1]).     *)
wp; ecall (commitment_encode commitment).
(* Outer kvec-iteration loop. Invariant tracks, for each processed component k < i:       *)
(*  (a) liftu (commitment.[k]) = poly_UseHint (liftu (_hints.[k])) (spec_commit.[k]);  *)
(*  (b) wpoly_urng ((q-1)/(2*gamma2)) commitment.[k]  (tight use_hints post = [0..15]) *)
while (0 <= i <= kvec /\ t1_encoded = _t1enc /\ challenge_as_ntt = _ch /\
       a_times_signer_response = _az /\ hints = _hints /\
       wpoly_ntt_orng _ch /\
       wpolykvec_urng (kvec_unflatten256 _hints) 2 /\
       wpolykvec_srng (kvec_unflatten256 _az) (q-1) (q-1) /\
       (forall k, 0 <= k < i =>
          liftu_wpoly (kvec_unflatten256 commitment).[k] =
            poly_UseHint
              (liftu_wpoly (kvec_unflatten256 _hints).[k])
              (signer_commitment_spec _t1enc _ch _az).[k] /\
          wpoly_urng ((q - 1) %/ (2 * gamma2)) (kvec_unflatten256 commitment).[k])
      ); last first.
+ (* Exit: aggregate per-component invariant to kvec level and bridge to w1Encode.    *)
  auto => |> Hch_rng Hhints_rng Haz_rng; split; 1: smt(gt0_k).
  move => cm_exit i_exit Hng Hi1 Hi2 Hdone.
  have Hlifts_cm :
      liftu_wpolykvec (kvec_unflatten256 cm_exit) =
      UseHint (liftu_wpolykvec (kvec_unflatten256 _hints))
              (signer_commitment_spec _t1enc _ch _az).
  + rewrite /UseHint; apply KArray.tP => k kb.
    rewrite KArray.map2iE 1:/# /= /liftu_wpolykvec KArray.mapiE 1:/# /=.
    rewrite KArray.mapiE 1:/# /=.
    by have /= [-> _] := Hdone k _; smt(gt0_k).
  (* commitment_encode's pre: the invariant bounds each component by hb_range *)
  split.
  + rewrite /wpolykvec_urng KArray.allP => k kbl.
    by have /= [_ Hrng] := Hdone k _; 1: smt(gt0_k).
  (* commitment_encode's post, polynomial by polynomial, against w1Encode *)
  move => _ encres Hunflat.
  rewrite Hlifts_cm in Hunflat.
  rewrite /w1Encode; apply BytesW1.tP => k kb.
  rewrite !BytesW1.get_of_list 1,2:/# get_to_list (w1_unflatteniE encres k) 1:/# Hunflat.
  have Hk : 0 <= k < kvec * w1_enc by move: kb; rewrite -w1vec_encE /w1vec_enc.
  have [Hq Hr] := blk_idx kvec w1_enc k gt0_w1_enc Hk.
  have Hhb : 1 <= hb_range - 1 by rewrite /hb_range; smt(gamma2_cases).
  have Hsz : forall p, size (SimpleBitPack p (hb_range - 1)) = w1_enc.
  + by move=> p; rewrite size_SimpleBitPack // ilog_w1 w1_encE.
  rewrite KArray.mapiE // /= Array_w1_enc.get_of_list ?Hsz //.
  rewrite (BitChunking.nth_flatten witness w1_enc).
  + by rewrite allP => s /mapP [wi [_ ->]] /=; rewrite Hsz.
  rewrite (nth_map witness); 1: by rewrite size_mkseq; smt(gt0_k).
  by rewrite nth_mkseq.
(* Loop body: 7-call chain (t1_decode → shift → ntt → pmmar → subtract_to_intt_range → *)
(*   invert_ntt → use_hints) + writeback. The ecall chain is structurally threaded     *)
(* below.                                                                              *)
wp.
ecall (polynomial__use_hints_correct commitment_element hints_element).
wp.
ecall (polynomial__invert_ntt_montgomery_correct commitment_element).
ecall (polynomial__subtract_to_intt_range_correct commitment_element az_element c_times_t1).
wp.
ecall (polynomial__pointwise_montgomery_multiply_and_reduce_correct
         c_times_t1 challenge_as_ntt t1_element).
ecall (polynomial__ntt_correct t1_element).
ecall (polynomial____shift_coefficients_left_correct t1_element).
ecall (t1_decode_polynomial
         (Array320.Array320.init
            (fun j => t1_encoded.[(q_bits - d) * n %/ 8 * i + j]))).
auto => /> &hr Hi1 Hi2 Hch_rng Hhints_rng Haz_rng Hdone Hguard.
move => result Hliftu_t1 Hurng_t1 Hurng_t1_1024 result0 Hto_sint_shift Hsrng_shift.
(* ntt's and pmmar's pres are the ranges at hand (ntt_irng = srng (q-1); *)
(* ntt_orng = bmul_irng): discharged by auto                              *)
move => _ result1 Hlifts_ntt Horng_ntt _ _ result2 Hlifts_pmmar Hsrng_pmmar.
(* subtract's pre: wpoly_srng on az slice *)
split.
+ have /= Hslice := kvec_slice_eq _az (i{hr} * n) _ _; 1,2: smt().
  have Hdiv : i{hr} * n %/ n = i{hr} by smt().
  move: Hslice; rewrite Hdiv => Hslice.
  rewrite -Hslice.
  by move: Haz_rng; rewrite /wpolykvec_srng KArray.allP => H; apply H; smt(gt0_k).
(* invert_ntt's pre is the range of subtract_to_intt_range *)
move => _ result4 Hlifts_sub _ result6 Hlifts_invntt Hsrng_invntt.
(* use_hints' pre: the invNTT output widened to (-q, q), and the hints slice *)
split.
+ split; 1: by apply (wpoly_srng_widen _ invntt_obound invntt_obound);
    smt(invntt_obound_add_eta_le param_sets).
  have /= Hslice_h := kvec_slice_eq _hints (i{hr} * n) _ _; 1,2: smt().
  have Hdiv_h : i{hr} * n %/ n = i{hr} by smt().
  move: Hslice_h; rewrite Hdiv_h => Hslice_h.
  rewrite -Hslice_h.
  by move: Hhints_rng; rewrite /wpolykvec_urng KArray.allP => H; apply H; smt(gt0_k).
move => _ _ result7 Hliftu_useh Hurng_useh.
(* Final goal: invariant at i+1 *)
split; 1: smt().
move => k Hk_lo Hk_hi.
have /= Hwb :=
  kvec_unflatten256_writeback_iE commitment{hr} result7 (i{hr} * n) k _ _;
  1,2: smt(gt0_k).
rewrite Hwb.
case (k = i{hr}) => Hki.
+ (* New component k = i *)
  subst k; have Hnnd : i{hr} * n %/ n = i{hr} by smt().
  rewrite Hnnd ifT //; split; last exact Hurng_useh.
  rewrite Hliftu_useh.
  (* Match poly_UseHint's two args *)
  have H_hints_slice : liftu_wpoly (init (fun (i_0 : int) => _hints.[i{hr} * n + i_0])) =
                       (liftu_wpoly (kvec_unflatten256 _hints).[i{hr}]).
  + have /= Hslice_h2 := kvec_slice_eq _hints (i{hr} * n) _ _; 1,2: smt().
    move: Hslice_h2; rewrite Hnnd => Hslice_h2.
    by rewrite Hslice_h2.
  rewrite H_hints_slice; congr.
  (* Algebraic chain: lifts result6 = (signer_commitment_spec ...).[i] *)
  (* the inverse NTT consumes Montgomery form: read the subtraction through liftm *)
  have Hm : liftm_wpoly result4 =
      liftm_wpoly (init (fun (i_0 : int) => _az.[i{hr} * n + i_0])) &+
      (&-) (basemul (lifts_wpoly _ch) (lifts_wpoly result1)).
  + by rewrite -Hlifts_pmmar /liftm_wpoly Hlifts_sub scaleD scaleN.
  rewrite Hlifts_invntt Hm Hlifts_ntt.
  (* Unfold signer_commitment_spec + decompose the kvec ops *)
  rewrite /signer_commitment_spec /invnttv KArray.mapiE; 1: smt(gt0_k).
  rewrite polykvec_sub_iE; 1: smt(gt0_k).
  congr; congr.
  + (* liftm_wpoly az_slice = (liftm_wpolykvec ...).[i] *)
    rewrite /liftm_wpolykvec mapiE; 1: smt(gt0_k).
    congr; by rewrite -kvec_slice_eq; smt().
  (* Remaining: basemul _ch (ntt (lifts result0))
       = (&-) ((ntt_smul _ch (nttv (smul t1_spec (incoeff 2^d)))).[i])  *)
  (* Wait — need to match against the FULL (&-) term *)
  congr.
  rewrite /ntt_smul KArray.mapiE; 1: smt(gt0_k).
  rewrite /= /nttv KArray.mapiE; 1: smt(gt0_k).
  rewrite /smul KArray.mapiE; 1: smt(gt0_k).
  rewrite /=.
  (* Bridge: lifts_wpoly (shift result) = smul t1_spec (incoeff 2^d) at index i.      *)
  (* Per-coeff: Hto_sint_shift gives to_sint = to_uint * 2^d. After incoeffM and      *)
  (* Zq commutativity the remaining obligation reduces to the byte-list equality      *)
  (*   Array320.to_list (init (fun k => _t1enc.[320*i + k])) =                         *)
  (*   take 320 (drop (320*i) (to_list _t1enc))                                        *)
  (* which we close via eq_from_nth + size_take/size_drop + get_to_list/initiE.        *)
  have Hlifts_shift_eq :
      lifts_wpoly result0 = map ((( * ) (incoeff (2^d))))
                                (t1_from_t1enc _t1enc).[i{hr}].
  + apply Array256.tP => j jb.
    rewrite /lifts_wpoly mapiE 1:/# /= (Hto_sint_shift j jb).
    rewrite mapiE 1:/# /=.
    rewrite /t1_from_t1enc KArray.initiE; 1: smt(gt0_k).
    rewrite /=.
    rewrite incoeffM Zq.ComRing.mulrC; congr.
    have <- : liftu_wpoly result = SimpleBitUnpack
                (take 320 (drop (320 * i{hr}) (to_list _t1enc))) 1023.
    + rewrite Hliftu_t1 /b_t1 /=; congr.
      apply (eq_from_nth witness).
      + rewrite Array320.Array320.size_to_list size_take 1:/# size_drop 1:/#
                size_to_list /= /#.
      move => i0 Hi0.
      move: Hi0; rewrite Array320.Array320.size_to_list => Hi0.
      rewrite Array320.Array320.get_to_list Array320.Array320.initiE 1:/# /=.
      rewrite nth_take 1:/# 1:/# nth_drop 1:/# 1:/#.
      by rewrite get_to_list.
    by rewrite /liftu_wpoly mapiE 1:/#.
  rewrite Hlifts_shift_eq.
  (* basemul (lifts _ch) X = basemul X (lifts _ch) — use tP + init.                   *)
  (* W13_eq normalizes XWord13.W13.modulus (= 8192 = 2^d) on LHS to match RHS's 8192. *)
  apply Array256.tP => j jb.
  have W13_eq : XWord13.W13.modulus = 8192 by smt(XWord13.W13.ge2_modulus).
  rewrite W13_eq.
  rewrite /basemul !initiE 1,2:/# /=; first smt(gt0_k).
  by rewrite Zq.ComRing.mulrC.
+ (* Old component k < i: via Hdone *)
  have -> : (k = i{hr} * n %/ n) = false by smt().
  rewrite /=.
  by have /= := Hdone k _; first smt().
qed.

lemma reconstruct_signer_commitment_ph
      (_t1enc : W8.t Array_t1_enc.t) (_ch : W32.t Array256.t)
      (_az : W32.t Array_kpolys.t) (_hints : W32.t Array_kpolys.t) :
    phoare [ M.reconstruct_signer_commitment :
        t1_encoded = _t1enc /\ challenge_as_ntt = _ch /\
        a_times_signer_response = _az /\ hints = _hints /\
        wpoly_ntt_orng _ch /\
        wpolykvec_urng (kvec_unflatten256 _hints) 2 /\
        wpolykvec_srng (kvec_unflatten256 _az) (q-1) (q-1)
        ==>
        BytesW1.of_list (to_list res) =
          w1Encode (UseHint (liftu_wpolykvec (kvec_unflatten256 _hints))
                            (signer_commitment_spec _t1enc _ch _az))
    ] = 1%r
  by conseq reconstruct_signer_commitment_ll
            (reconstruct_signer_commitment_correct _t1enc _ch _az _hints).

(* the threshold of the norm check of the signer response *)
lemma thr_gamma1E : (1 `<<` gamma1m1_bits) - tau * Eta = gamma1 - Beta.
proof. by rewrite /(`<<`) /gamma1m1_bits /gamma1 /Beta ifT; [smt(param_sets) | done]. qed.

lemma gamma1_q2 : gamma1 <= q %/ 2 by smt(gamma1_cases).

lemma gamma1_beta_bnd : 0 < gamma1 - Beta <= q %/ 2 by smt(gamma1_q2 beta_gamma1_lt gt0_beta).

(* ==================================================================== *)
(* The hint decoding of the specification (HintBitUnpack, Alg. 21) as   *)
(* a function                                                           *)
(* ==================================================================== *)

(* block i of y is well formed: counts in range, positions increasing   *)
op hblock_ok (y : W8.t list) (i : int) : bool =
     hd_prev y i <= hd_cnt y i <= w_hint
  /\ forall k, hd_prev y i < k < hd_cnt y i =>
       to_uint (nth witness y (k - 1)) < to_uint (nth witness y k).

op hint_ok (y : W8.t list) : bool =
     (forall i, 0 <= i < kvec => hblock_ok y i)
  /\ (forall k, hd_prev y kvec <= k < w_hint => to_uint (nth witness y k) = 0).

lemma hintBitUnpack_h (_y : W8.t list) :
  hoare [ HintPackUnpack.hintBitUnpack : arg = _y ==>
            res = if hint_ok _y then Some (hd_dec _y) else None ].
proof.
proc.
while (y = _y /\ (!error => hd_prev _y kvec <= index
          /\ (forall k, 0 <= k < kvec => hblock_ok _y k /\ h.[k] = hd_pos _y (hd_prev _y k) (hd_cnt _y k))
          /\ forall k, hd_prev _y kvec <= k < index => to_uint (nth witness _y k) = 0)
       /\ (error => !hint_ok _y)).
- auto => &hr [[-> [h1 h2]] [hlt hne]].
  have [hp [hb hz]] := h1 hne; case: (to_uint (nth witness _y index{hr}) <> 0) => hnz.
  + rewrite /= /hint_ok negb_and; right; rewrite negb_forall /=; exists index{hr}.
    by rewrite !negb_imply; do ! split => //; smt().
  rewrite /= hne /=; do 2! (split; 1: smt()).
  by move=> k hk; case: (k = index{hr}) => [->|?]; [smt() | apply hz; smt()].
while (y = _y /\ 0 <= i <= kvec
       /\ (!error => index = hd_prev _y i
            /\ (forall k, 0 <= k < i => hblock_ok _y k /\ h.[k] = hd_pos _y (hd_prev _y k) (hd_cnt _y k)))
       /\ (error => !hint_ok _y)); last first.
- auto => &hr ->; split; 1: smt(gt0_k).
  move=> e h0 i0 idx hc [_ [hi [hne he]]]; split.
  + split => //; split => // hne'; have [-> hk] := hne hne'.
    have -> : i0 = kvec by smt().
    by split => //; smt().
  move=> e1 idx1 hc1 [_ [hne1 he1]]; case: e1 hc1 hne1 he1 => hc1 hne1 he1.
  + by rewrite he1.
  have [hp [hb hz]] := hne1 _ => //; have hok : hint_ok _y.
  + split => [k hk | k hk]; [by have := hb k hk | apply hz; smt()].
  rewrite hok /=; apply KArray.tP => k hk; rewrite /hd_dec KArray.initiE //=; by have := hb k hk.
seq 1 : (y = _y /\ 0 <= i < kvec /\ !error /\ index = hd_prev _y i
         /\ (forall k, 0 <= k < i => hblock_ok _y k /\ h.[k] = hd_pos _y (hd_prev _y k) (hd_cnt _y k))
         /\ h.[i] = hd_pos _y index index).
- auto => &hr [[-> [hi [hne _]]] [hlt he]]; have [hidx hk] := hne he.
  rewrite /= hd_pos_nil KArray.set_eqiE 1,2:/# /=; split; 1: smt().
  split => //; split => // k hk1.
  by rewrite KArray.set_neqiE 1,2:/#; apply hk.
if.
- auto => &hr [[-> [hi [hne [hidx [hk _]]]]] hc] /=; split; 1: smt().
  rewrite /hint_ok negb_and; left; rewrite negb_forall /=; exists i{hr}.
  by rewrite /hblock_ok -hidx; smt().
wp; while (y = _y /\ 0 <= i < kvec /\ _first = hd_prev _y i /\ hd_prev _y i <= index <= hd_cnt _y i <= w_hint
  /\ (forall k, 0 <= k < i => hblock_ok _y k /\ h.[k] = hd_pos _y (hd_prev _y k) (hd_cnt _y k))
  /\ (!error => (forall k, hd_prev _y i < k < index =>
                   to_uint (nth witness _y (k - 1)) < to_uint (nth witness _y k))
               /\ h.[i] = hd_pos _y (hd_prev _y i) index)
  /\ (error => !hint_ok _y)); last first.
- auto => &hr [[-> [hi [hne [hidx [hk hh]]]]] hc] /=.
  have hc' : hd_prev _y i{hr} <= hd_cnt _y i{hr} <= w_hint by rewrite /hd_cnt -hidx; smt().
  split.
  + rewrite -hidx hh /=; do ! split => //; smt().
  move=> e h0 idx hc2 [_ [_ [hb [hk' [hne' he']]]]].
  case: e hc2 hne' he' => hc2 hne' he' /=.
  + by split; [smt() | apply he'].
  have [hinc hhi] := hne' _ => //.
  have hidx' : idx = hd_cnt _y i{hr} by move: hc2; rewrite /hd_cnt /=; smt().
  split; 1: smt(); split => //.
  + by rewrite /hd_prev hidx' ifF 1:/#.
  move=> k hk1; case: (k = i{hr}) => [->|hki]; last by apply hk'; smt().
  by rewrite hhi -hidx'; split => //; rewrite /hblock_ok -hidx'; smt().
if.
- auto => &hr [[[-> [hi [-> [hb [hk [hne _]]]]]] [hlt he]] hc] /=.
  do 3! (split => //).
  rewrite /hint_ok negb_and; left; rewrite negb_forall /=; exists i{hr}.
  rewrite /hblock_ok negb_imply negb_and; split; 1: smt().
  right; rewrite negb_forall /=; exists index{hr}; smt().
auto => &hr [[[-> [hi [-> [hb [hk [hne _]]]]]] [hlt he]] hc] /=.
have [hinc hh] := hne he; rewrite he /=.
split => //; split; 1: by move: hlt hb; rewrite /hd_cnt; smt().
split.
- by move=> k hk1; rewrite KArray.set_neqiE 1,2:/#; apply hk.
split.
- by move=> k hk1; case: (k = index{hr}) => [->|?]; [smt() | apply hinc; smt()].
by rewrite KArray.set_eqiE 1,2:/# hh hd_pos_rcons //; smt().
qed.

lemma hintBitUnpack_ll : islossless HintPackUnpack.hintBitUnpack.
proof.
proc; while true (2 * (w_hint - index) + b2i (!error)); 1: by move=> z'; auto => /#.
wp; while true (2 * (kvec - i) + b2i (!error)).
+ move=> z'; sp; if; 1: by auto => /#.
  by wp; while true (2 * (W8.to_uint (nth witness y (w_hint + i)) - index) + b2i (!error));
     [by move=> z''; auto => /# | auto => /#].
by auto => /#.
qed.

(* the hint decoding of the code, against [hint_ok] and [hd_dec]       *)
op decode_hint_post (y : W8.t list) (r : W32.t Array_kpolys.t * W64.t) : bool =
     (!hint_ok y => r.`2 = -W64.one)
  /\ (hint_ok y => r.`2 = W64.zero
      /\ liftu_wpolykvec (kvec_unflatten256 r.`1) = hd_dec y
      /\ wpolykvec_urng (kvec_unflatten256 r.`1) 2).

lemma decode_hint_ph (_he : W8.t Array_hint_enc.t) :
  phoare [ M.signature____decode_hint : arg.`2 = _he ==>
     decode_hint_post (Array_hint_enc.to_list _he) res ] = 1%r.
proof.
bypr => &m hpre.
have h1 : Pr[HintPackUnpack.hintBitUnpack(Array_hint_enc.to_list _he) @ &m :
             res = if hint_ok (Array_hint_enc.to_list _he)
                   then Some (hd_dec (Array_hint_enc.to_list _he)) else None] = 1%r.
- byphoare (: arg = Array_hint_enc.to_list _he ==> _) => //.
  by conseq hintBitUnpack_ll (hintBitUnpack_h (Array_hint_enc.to_list _he)).
have h2 : Pr[HintPackUnpack.hintBitUnpack(Array_hint_enc.to_list _he) @ &m :
             res = if hint_ok (Array_hint_enc.to_list _he)
                   then Some (hd_dec (Array_hint_enc.to_list _he)) else None]
       <= Pr[M.signature____decode_hint(hints{m}, hint_encoded{m}) @ &m :
               decode_hint_post (Array_hint_enc.to_list _he) res].
- byequiv SG.decode_hint => //; 1: by rewrite hpre.
  move=> &1 &2 [h3 h4] hr; rewrite /decode_hint_post.
  by case: (hint_ok (Array_hint_enc.to_list _he)) => hok;
     [move: h4; rewrite hr hok | move: h3; rewrite hr hok].
have : Pr[M.signature____decode_hint(hints{m}, hint_encoded{m}) @ &m :
            decode_hint_post (Array_hint_enc.to_list _he) res] <= 1%r
  by rewrite Pr [mu_le1].
smt().
qed.

(* ==================================================================== *)
(* The public values the code declassifies, as functions of its inputs *)
(* ==================================================================== *)

(* the commitment hash c~ of the signature                              *)
op sig_ct (sg : W8.t Array_sig_enc.t) : W8.t Array_ctilde.t =
  Array_ctilde.init (fun i => sg.[i]).

(* the signer response z of the signature (BitUnpack, Alg. 27)          *)
op sig_z (sg : W8.t Array_sig_enc.t) : polylvec =
  LArray.map (fun p => BitUnpack (Array_gamma1_enc.to_list p) (gamma1 - 1) gamma1)
             (z_unflatten (Array_z_enc.init (fun i => sg.[ctilde + i]))).

(* the same signer response, as the array of 32-bit words of the code   *)
(* (centered representatives of the coefficients)                       *)
op sig_zw (sg : W8.t Array_sig_enc.t) : W32.t Array_lpolys.t =
  Array_lpolys.init (fun i => W32.of_int (crepr (sig_z sg).[i %/ 256].[i %% 256])).

(* the hint encoding of the signature                                   *)
op sig_hint (sg : W8.t Array_sig_enc.t) : W8.t list =
  Array_hint_enc.to_list
    (Array_hint_enc.init (fun i => sg.[ctilde + lvec * ((gamma1_bits * 256) %/ 8) + i])).

(* the outcome of the norm test of z, declassified: 0 iff the infinity *)
(* norm of z is below gamma1 - beta                                     *)
op z_bad (sg : W8.t Array_sig_enc.t) : W64.t =
  if infnorm_lt (sig_z sg) (gamma1 - Beta) then W64.zero else W64.one.

(* the seed rho of the verification key                                 *)
op vk_rho (vk : W8.t Array_pk_enc.t) : Bytes32.t =
  Bytes32.of_list (Array32.to_list (Array32.init (fun i => vk.[i]))).

(* the expected commitment hash H(mu || w1Encode(UseHint(h, Az - ct1 2^d))) *)
op ver_hash (vk : W8.t Array_pk_enc.t) (sg : W8.t Array_sig_enc.t) (ctx msg : W8.t list)
   : W8.t Array_ctilde.t =
  let pk = BytesPK.of_list (Array_pk_enc.to_list vk) in
  let mu = H_mu (H_tr pk) ([W8.zero; truncateu8 (W64.of_int (size ctx))] ++ ctx ++ msg) in
  let t1 = t1_from_t1enc (Array_t1_enc.init (fun i => vk.[32 + i])) in
  let c = (sampleInBall (BytesCT.of_list (Array_ctilde.to_list (sig_ct sg)))).`1 in
  let wapprox = invnttv (ntt_mulmxv (expandA (vk_rho vk)) (nttv (sig_z sg))
                         - ntt_smul (ntt c) (nttv (smul t1 (incoeff (2^d))))) in
  let w1 = UseHint (hd_dec (sig_hint sg)) wapprox in
  Array_ctilde.of_list witness (BytesCT.to_list (H_ct mu (w1Encode w1))).

(* the mask declassified by the comparison of the hashes l and r: byte  *)
(* i is 0xFF iff l and r agree at the bytes 16 k + i                    *)
op cmp_vec (l r : W8.t Array_ctilde.t) : W128.t =
  W16u8.pack16_t (W16u8.Pack.init (fun i =>
    if lane_eq l r (ctilde %/ 16) i then W8.onew else W8.zero)).

op cmp_mask (l r : W8.t Array_ctilde.t) : W64.t = zeroextu64 (MOVEMASK_16u8 (cmp_vec l r)).
(* ==================================================================== *)
(* The callees of the verification                                     *)
(* ==================================================================== *)

lemma signature_decodeP (sg : W8.t Array_sig_enc.t) :
  hoare [ M.signature____decode : arg.`3 = sg ==>
       lifts_wpolylvec (lvec_unflatten256 res.`1) = sig_z sg
    /\ wpolylvec_srng (lvec_unflatten256 res.`1) (gamma1 - 1) gamma1
    /\ decode_hint_post (sig_hint sg) (res.`2, res.`3) ].
proof.
have h1 := decode_hint_ph (Array_hint_enc.init (fun i => sg.[ctilde + lvec * ((gamma1_bits * 256) %/ 8) + i])).
have h2 := SG.G1.gamma1_decode_ph (Array_z_enc.init (fun i => sg.[ctilde + i])).
proc; wp; call (: hint_encoded = Array_hint_enc.init (fun i => sg.[ctilde + lvec * ((gamma1_bits * 256) %/ 8) + i])
         ==> decode_hint_post (sig_hint sg) res); 1: by conseq h1 => //; rewrite /sig_hint.
wp; call (: encoded = Array_z_enc.init (fun i => sg.[ctilde + i]) ==>
     lifts_wpolylvec (lvec_unflatten256 res) = sig_z sg
  /\ wpolylvec_srng (lvec_unflatten256 res) (gamma1 - 1) gamma1); 1: by conseq h2.
by auto => &hr -> /= r0 [-> ->] /= [r1 r2] h3.
qed.

(* the decoding of the signature, against the specification and      *)
(* against the decoding functions above                                *)
lemma signature_decode_spec (_s : W8.t Array_sig_enc.t) :
    equiv [ SigEncDec.sigDecode ~ M.signature____decode :
       arg{1} = BytesSig.init (fun i => _s.[i])
    /\ arg{2}.`3 = _s
       ==>
       res{1}.`1 = BytesCT.init (fun i => _s.[i])
    /\ lifts_wpolylvec (lvec_unflatten256 res{2}.`1) = res{1}.`2
    /\ wpolylvec_srng (lvec_unflatten256 res{2}.`1) (gamma1-1) gamma1
    /\ (res{1}.`3 = None  => res{2}.`3 = -W64.one)
    /\ (res{1}.`3 <> None =>
          res{2}.`3 = W64.zero
       /\ liftu_wpolykvec (kvec_unflatten256 res{2}.`2) = oget res{1}.`3
       /\ wpolykvec_urng (kvec_unflatten256 res{2}.`2) 2)
    /\ lifts_wpolylvec (lvec_unflatten256 res{2}.`1) = sig_z _s
    /\ decode_hint_post (sig_hint _s) (res{2}.`2, res{2}.`3)
   ].
proof.
by conseq (signature_decode _s) _ (signature_decodeP _s) => /> /#.
qed.

(* the norm test of the signer response, with its exact outcome         *)
lemma check_norm_h (_a : W32.t Array_lpolys.t) :
  hoare [ M.row_vector____check_infinity_norm :
       arg.`1 = _a /\ arg.`2 = gamma1 - Beta
    /\ wpolylvec_srng (lvec_unflatten256 _a) (gamma1 - 1) gamma1
    ==> res = if wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 _a)
              then W64.zero else W64.one ].
proof.
have Hlvec := gt0_l.
have Hgamma1 := gamma1_cases.
proc => /=.
while (0 <= i <= lvec /\ threshold = gamma1 - Beta /\ vector = _a
  /\ wpolylvec_srng (lvec_unflatten256 _a) (gamma1 - 1) gamma1
  /\ result = if (forall k, 0 <= k < i =>
                   wpoly_srng (gamma1 - Beta - 1) (gamma1 - Beta - 1) (lvec_unflatten256 _a).[k])
              then W64.zero else W64.one).
- exlim i => _i.
  wp; call (polynomial____check_infinity_norm_correct ((lvec_unflatten256 _a).[_i]) (gamma1 - Beta)).
  auto => /> &hr hi1 Hrng hlt.
  split.
  + split; 1: by have := beta_gamma1_lt; have := gt0_beta; smt().
    split.
    * rewrite Array256.tP => k kb; rewrite Array256.initiE 1:/# /= /lvec_unflatten256.
      by rewrite initiE 1:/# /= Array256.get_of_list 1:/# Array_lpolys.nth_sub /#.
    move : Hrng; rewrite /wpolylvec_srng /wpoly_srng !allP /= => H.
    have := H _i _; 1: smt().
    by rewrite allP; smt(gamma1_cases).
  move=> _ _ _ _ r0 h0 h1; split; 1: smt().
  have -> : (forall k, 0 <= k < _i + 1 =>
               wpoly_srng (gamma1 - Beta - 1) (gamma1 - Beta - 1) (lvec_unflatten256 _a).[k])
         = ((forall k, 0 <= k < _i =>
               wpoly_srng (gamma1 - Beta - 1) (gamma1 - Beta - 1) (lvec_unflatten256 _a).[k])
            /\ wpoly_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 _a).[_i]).
  + rewrite /wpoly_infnorm_lt eq_iff; split => [h | [h h'] k hk].
    * by split => [k hk|]; apply h; smt().
    by case: (k = _i) => [->//|?]; apply h; smt().
  case: (wpoly_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 _a).[_i]) => hn.
  + by rewrite h0 //= W64.orw0.
  by rewrite h1 //=; case: (forall k, 0 <= k < _i =>
       wpoly_srng (gamma1 - Beta - 1) (gamma1 - Beta - 1) (lvec_unflatten256 _a).[k]).
auto => &hr [-> [-> hr]] /=; split; 1: smt().
move=> i0 r0 hc [hi [_ ->]].
have -> : i0 = lvec by smt().
by rewrite /wpolylvec_infnorm_lt /wpolylvec_srng allP.
qed.

lemma check_norm_ph (_a : W32.t Array_lpolys.t) :
  phoare [ M.row_vector____check_infinity_norm :
       arg.`1 = _a /\ arg.`2 = gamma1 - Beta
    /\ wpolylvec_srng (lvec_unflatten256 _a) (gamma1 - 1) gamma1
    ==> res = if wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 _a)
              then W64.zero else W64.one ] = 1%r.
proof.
conseq (row_vector____check_infinity_norm_correct _a (gamma1 - Beta)) (check_norm_h _a) => //.
by move=> &hr _ r; case: (wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 _a)) => _ //=;
  split => -> //; rewrite W64.to_uint_eq.
qed.

lemma cmp_vecE (l r : W8.t Array_ctilde.t) (v : W128.t) :
  (forall i, 0 <= i < 16 => v \bits8 i =
     if lane_eq l r (ctilde %/ 16) i then W8.onew else W8.zero) =>
  v = cmp_vec l r.
proof.
move=> hv; rewrite -(W16u8.unpack8K v) /cmp_vec; congr.
apply W16u8.Pack.ext_eq => i hi.
by rewrite W16u8.Pack.initiE //= W16u8.get_unpack8 // hv.
qed.

(* The comparison of the two commitment hashes, 16 bytes at a time: byte
   i of the accumulated mask is 0xFF when the bytes 16 k + i of the hashes
   are equal for every block k read so far, and 0x00 otherwise. The mask
   is declassified. *)
lemma compare_commitment_hashes_ll : islossless M.__compare_commitment_hashes.
proof.
have hct : 16 <= ctilde /\ ctilde %% 16 = 0 by rewrite /ctilde; smt(param_sets).
proc.
wp; while (0 <= offset <= ctilde /\ offset %% 16 = 0) (ctilde - offset).
+ by move=> z; auto => /> /#.
by auto => /> /#.
qed.

lemma compare_commitment_hashes_h (_lhs _rhs : W8.t Array_ctilde.t) :
  hoare [ M.__compare_commitment_hashes : arg = (_lhs, _rhs) ==>
       res.`1 = [Leak_W64 (cmp_mask _lhs _rhs)]
    /\ res.`2 = if _lhs = _rhs then W64.of_int 0 else -W64.one ].
proof.
have hct : 16 <= ctilde /\ ctilde %% 16 = 0 by rewrite /ctilde; smt(param_sets).
proc; wp.
while (lhs = _lhs /\ rhs = _rhs /\ leak = [] /\ 16 <= offset <= ctilde /\ offset %% 16 = 0 /\
  forall i, 0 <= i < 16 => result_vec \bits8 i =
    if lane_eq _lhs _rhs (offset %/ 16) i then W8.onew else W8.zero).
- auto => &hr |> h16 hle hmod hrv hlt; do 2!(split; 1: smt()).
  move=> i h0 h1; rewrite VPCMPEQ_16u8_bitsE //.
  rewrite (get128_ctildeE lhs{hr} offset{hr} i) 1..3:/#.
  rewrite (get128_ctildeE rhs{hr} offset{hr} i) 1..3:/# hrv 1:/#.
  have hm : offset{hr} = 16 * (offset{hr} %/ 16) by smt().
  have -> : (offset{hr} + 16) %/ 16 = offset{hr} %/ 16 + 1 by smt().
  have -> : lane_eq lhs{hr} rhs{hr} (offset{hr} %/ 16 + 1) i
            = (lane_eq lhs{hr} rhs{hr} (offset{hr} %/ 16) i
               /\ lhs{hr}.[offset{hr} + i] = rhs{hr}.[offset{hr} + i]).
  + rewrite /lane_eq eq_iff; split => [h | [h hl] k hk].
    * by split => [k hk | ]; [apply h; smt() | rewrite {1 2}hm; apply h; smt()].
    case: (k < offset{hr} %/ 16) => hk'; 1: by apply h; smt().
    by rewrite (_ : k = offset{hr} %/ 16) 1:/# -hm.
  by case: (lane_eq lhs{hr} rhs{hr} (offset{hr} %/ 16) i);
     case: (lhs{hr}.[offset{hr} + i] = rhs{hr}.[offset{hr} + i]).
auto => &hr |>; split.
- split; 1: smt().
  move=> i h0 h1; rewrite VPCMPEQ_16u8_bitsE 1:/#.
  rewrite (get128_ctildeE lhs{hr} 0 i) 1..3:/# (get128_ctildeE rhs{hr} 0 i) 1..3:/# /lane_eq /=.
  have -> // : (forall k, 0 <= k < 1 => lhs{hr}.[16 * k + i] = rhs{hr}.[16 * k + i])
               = (lhs{hr}.[i] = rhs{hr}.[i]).
  by rewrite eq_iff; split => [h | h k hk]; [apply (h 0) | rewrite (_ : k = 0) 1:/#].
move=> off rv hnlt h16 hle hmod hrv.
have hoff : off = ctilde by smt().
have hcv : rv = cmp_vec lhs{hr} rhs{hr} by apply cmp_vecE; rewrite -hoff.
have hb : forall i, 0 <= i < 16 => rv \bits8 i = W8.onew \/ rv \bits8 i = W8.zero.
- by move=> i hi; rewrite hrv //; case: (lane_eq lhs{hr} rhs{hr} (off %/ 16) i).
have heq : (forall i, 0 <= i < 16 => rv \bits8 i = W8.onew) <=> lhs{hr} = rhs{hr}.
- split => [h | he i hi]; last by rewrite hrv // ifT // /lane_eq he.
  apply Array_ctilde.tP => j hj.
  have := h (j %% 16) _; 1: smt().
  rewrite hrv 1:/#; case: (lane_eq lhs{hr} rhs{hr} (off %/ 16) (j %% 16)) => hl /=.
  + have := hl (j %/ 16) _; 1: smt().
    by rewrite (_ : 16 * (j %/ 16) + j %% 16 = j) 1:/#.
  by rewrite W8.to_uint_eq W8.to_uint0 W8.to_uint_onew.
have hres := movemask_onesE rv hb; rewrite heq in hres.
rewrite /cmp_mask -hcv hres.
by case: (lhs{hr} = rhs{hr}) => //= _; apply W64.to_uint_eq; rewrite W64.of_uintK W64.to_uintN W64.to_uint1.
qed.

lemma compare_commitment_hashes_ph (_lhs _rhs : W8.t Array_ctilde.t) :
  phoare [ M.__compare_commitment_hashes : arg = (_lhs, _rhs) ==>
       res.`1 = [Leak_W64 (cmp_mask _lhs _rhs)]
    /\ res.`2 = if _lhs = _rhs then W64.of_int 0 else -W64.one ] = 1%r.
proof. by conseq compare_commitment_hashes_ll (compare_commitment_hashes_h _lhs _rhs). qed.

lemma z_badE (sg : W8.t Array_sig_enc.t) (sv : W32.t Array_lpolys.t) :
     lifts_wpolylvec (lvec_unflatten256 sv) = sig_z sg
  => wpolylvec_srng (lvec_unflatten256 sv) (gamma1 - 1) gamma1
  => (if wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 sv) then W64.zero else W64.one)
     = z_bad sg.
proof.
move=> hz hr; rewrite /z_bad -hz.
have hb := gamma1_beta_bnd.
have -> // : wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 sv)
           = infnorm_lt (lifts_wpolylvec (lvec_unflatten256 sv)) (gamma1 - Beta).
rewrite eq_iff; split; 1: exact wpolylvec_infnorm_liftE.
by apply (wpolylvec_infnorm_unliftE _ (gamma1 - 1) gamma1) => //; smt(gamma1_q2).
qed.

(* the decoded signer response, declassified, is sig_zw sg *)
lemma sig_zwE (sg : W8.t Array_sig_enc.t) (sv : W32.t Array_lpolys.t) :
     lifts_wpolylvec (lvec_unflatten256 sv) = sig_z sg
  => wpolylvec_srng (lvec_unflatten256 sv) (gamma1 - 1) gamma1
  => sv = sig_zw sg.
proof.
move=> hz hr; rewrite /sig_zw -hz; apply Array_lpolys.tP => i hi.
rewrite Array_lpolys.initiE //= /lifts_wpolylvec LArray.mapiE 1:/# /= /lifts_wpoly Array256.mapiE 1:/# /=.
have hb : -(gamma1 - 1) <= to_sint (lvec_unflatten256 sv).[i %/ 256].[i %% 256] <= gamma1.
+ move: hr; rewrite /wpolylvec_srng /wpoly_srng LArray.allP => /(_ (i %/ 256) _); 1: smt(blk_idx).
  by move=> /= /Array256.allP => /(_ (i %% 256) _); 1: smt().
rewrite incoeffK_centered; 1,2: smt(gamma1_q2).
by rewrite -lvec_unflatten256iE // Avx2red.of_int_to_sint32.
qed.

(* ==================================================================== *)
(* The trace of the verification                                        *)
(* ==================================================================== *)

(* the decoded signer response z; then, when the signature decodes     *)
(* (well-formed hint) and passes the norm test of z: the leaks of the   *)
(* sampling of A (from the rho of vk) and of the challenge (from c~),   *)
(* and the mask of the comparison of the expected commitment hash with  *)
(* c~; nothing more otherwise                                           *)
op verify_leak (vk : W8.t Array_pk_enc.t) (sg : W8.t Array_sig_enc.t) (ctx msg : W8.t list)
   : leakages =
  Leak_arrW32 (Array_lpolys.to_list (sig_zw sg)) ::
  if hint_ok (sig_hint sg) /\ z_bad sg = W64.zero then
       MA.AE.matA_leak (Array32.init (fun i => vk.[i]))
    ++ chal_leak (sig_ct sg)
    ++ [Leak_W64 (cmp_mask (ver_hash vk sg ctx msg) (sig_ct sg))]
  else [].

(* ==================================================================== *)
(* The verification, correctness and trace in one equivalence           *)
(* ==================================================================== *)
lemma verify_internal_correct _m (vk : W8.t Array_pk_enc.t) (sg : W8.t Array_sig_enc.t)
      (ctx msg : W8.t list) :
    equiv [ MLDSA(MLDSA_XOFA, MLDSA_XOFS, MLDSA_XOF_SIB, SIB_RO).verify ~ M.__verify_internal :
       Glob.mem{2} = _m /\
       arg{1}.`1 = BytesPK.of_list (to_list verification_key{2})
    /\ arg{1}.`2 = BytesSig.init (fun i => signature_encoded{2}.[i])
    /\ 0 <= context_size{2} <= 255
    /\ 0 <= message_size{2}
    /\ 0 <= context_pointer{2} /\ context_pointer{2} + context_size{2} < 18446744073709551616
    /\ message_pointer{2} + message_size{2} < 18446744073709551616
    /\ arg{1}.`3 = [W8.zero; W8.of_int context_size{2}]
                   ++ memread _m context_pointer{2} context_size{2}
                   ++ memread _m message_pointer{2} message_size{2}
    /\ verification_key{2} = vk /\ signature_encoded{2} = sg
    /\ context_size{2} = size ctx /\ memread Glob.mem{2} context_pointer{2} context_size{2} = ctx
    /\ message_size{2} = size msg /\ memread Glob.mem{2} message_pointer{2} message_size{2} = msg
    /\ context_pointer{2} + size ctx < W64.modulus /\ message_pointer{2} + size msg < W64.modulus
       ==>
       Glob.mem{2} = _m /\
       res{1} = (res{2}.`2 = W64.of_int 0) /\
       res{2}.`1 = verify_leak vk sg ctx msg
   ].
proof.
proc => /=.
have hm1 : - W64.one <> W64.zero by rewrite W64.to_uint_eq W64.to_uintN.
have W13_eq : XWord13.W13.modulus = 8192 by smt(XWord13.W13.ge2_modulus).
seq 1 10 : (#pre /\ leak{2} = []); 1: by auto.
sp 1 0.
seq 1 0 : (#pre /\
    rho{1} = Bytes32.of_list (take 32 (BytesPK.to_list pk{1})) /\
    t1{1}  = KArray.init (fun i =>
        SimpleBitUnpack
          (take ((n * (q_bits-d)) %/ 8)
                (drop (((n * (q_bits-d)) %/ 8) * i + 32) (BytesPK.to_list pk{1})))
          (2^(q_bits - d) - 1))).
+ by ecall{1} (pkDecode_corr pk{1}); auto.
(* the decoding of the signature, against the spec and against sg *)
seq 1 1 : (#pre /\
    ct{1} = BytesCT.init (fun i => signature_encoded{2}.[i]) /\
    lifts_wpolylvec (lvec_unflatten256 signer_response{2}) = z{1} /\
    wpolylvec_srng (lvec_unflatten256 signer_response{2}) (gamma1 - 1) gamma1 /\
    (h{1} = None => result1{2} = -W64.one) /\
    (h{1} <> None =>
        result1{2} = W64.zero /\
        liftu_wpolykvec (kvec_unflatten256 hints{2}) = oget h{1} /\
        wpolykvec_urng (kvec_unflatten256 hints{2}) 2) /\
    lifts_wpolylvec (lvec_unflatten256 signer_response{2}) = sig_z sg /\
    decode_hint_post (sig_hint sg) (hints{2}, result1{2})).
+ by wp; ecall (signature_decode_spec signature_encoded{2}); auto => />.
(* z is declassified: it is sig_zw sg *)
seq 0 1 : (#{/~leak{2} = []}pre /\
    leak{2} = [Leak_arrW32 (Array_lpolys.to_list (sig_zw sg))]).
+ by auto => /> &1 &2 *; rewrite -(sig_zwE sg signer_response{2}).
(* the norm test of z, with its exact outcome *)
seq 0 1 : (#pre /\
    result2{2} = if wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 signer_response{2})
                 then W64.zero else W64.one).
+ by wp; ecall{2} (check_norm_ph signer_response{2}); auto => />; rewrite thr_gamma1E.
if {1}; last first.
(* the hint does not decode: nothing more is declassified *)
+ sp 0 2; rcondf {2} 1.
  + by auto => /> &hr *; smt(or64_ne0).
  auto => /> &2 *; split; 1: smt(or64_ne0).
  by rewrite /verify_leak; smt().
sp; if{2}; last first.
(* the norm test fails: nothing more is declassified *)
+ wp; call {1} (: true ==> true); 1: by proc*; exlim  rho => _rho;  call (SampleInBall_correct _rho).
  wp; call {1} (: true ==> true); 1: by proc*; exlim  rho => _rho;  call (ExpandA_correct _rho).
  auto => /> &1 &2 *.
  have hnl : !wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 signer_response{2})
    by smt(W64.or0w).
  have ? := wpolylvec_infnorm_unliftE (gamma1-Beta) (gamma1-1) gamma1
              (lvec_unflatten256 signer_response{2}) gamma1_beta_bnd _ gamma1_q2 _; 1,2: smt(gamma1_q2).
  split; 1: smt().
  rewrite /verify_leak -(z_badE sg signer_response{2}) // hnl /=.
  by rewrite ifF // negb_and; right; rewrite W64.to_uint_eq.
(* the verification proper: one chain of calls on each side *)
wp; ecall{2} (compare_commitment_hashes_ph expected_commitment_hash{2} (Array_ctilde.init (fun i => signature_encoded{2}.[0 + i]))).
wp; ecall{2} (derive_commitment_hash_ph message_representative{2} reconstructed_signer_commitment{2}).
wp; ecall{2} (derive_message_representative_ph verification_key_hash{2} ctx msg).
wp; ecall{2} (hash_verification_key_correct verification_key{2}).
wp; ecall{2} (reconstruct_signer_commitment_ph (Array_t1_enc.init (fun i => verification_key{2}.[32 + i]))
                          challenge{2} a_times_signer_response{2} hints{2}).
wp; ecall{2} (polynomial__ntt_ph challenge{2}).
wp; ecall{2} (sample____challengeP (Array_ctilde.init (fun i => signature_encoded{2}.[0 + i]))).
wp; ecall{2} (row_vector____multiply_with_matrix_A_ph matrix_A{2} signer_response{2}).
wp; ecall{2} (row_vector__ntt_ph signer_response{2}).
wp; ecall{2} (matrix_A_correct (Array32.init (fun i => verification_key{2}.[0 + i]))).
wp; ecall{1} (SampleInBall_correct ct{1}).
wp; ecall{1} (ExpandA_correct rho{1}).
auto => />.
move=> &1 &2 hcs0 hcs1 hms0 hcp0 hcp hmp hctx hmsg _ _ hzr hhN hhS hzs hnok hok hh h0.
have [hr1 [hlh hurg]] := hhS hh.
have hok' : hint_ok (sig_hint sg).
- by case: (hint_ok (sig_hint sg)) => // /hnok; rewrite hr1 eq_sym; rewrite to_uint_eq to_uintN /=.
have [_ [hlh' _]] := hok hok'.
have hinf : wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 signer_response{2}).
- by move: h0; rewrite hr1 W64.or0w;
    case: (wpolylvec_infnorm_lt (gamma1 - Beta) (lvec_unflatten256 signer_response{2})) => //;
    rewrite to_uint_eq.
have hzb : z_bad sg = W64.zero by rewrite -(z_badE sg signer_response{2}) // hinf.
(* the preconditions of the calls *)
move=> r4 hl4 hA hAu.
split; 1: by apply wpolylvec_srng_ntt_irng;
  apply (wpolylvec_srng_widen _ (gamma1-1) gamma1 (q-1) (q-1)) => //; smt(gamma1_q2).
move=> _ r5 hs5 ho5 hb5 r6 hm6 hs6 r7 hc7 hs7 hl7.
split; 1: by apply wpoly_srng_ntt_irng; apply (wpoly_srng_widen _ 1 1 (q-1) (q-1)) => //; smt().
move=> _ r8 hc8 ho8.
split; 1: exact hurg.
move=> _ r9 hw9 [l13 r13] /= -> ->.
have b64K : forall (x : Bytes64.t),
  Bytes64.of_list (Array64.to_list (Array64.of_list witness (Bytes64.to_list x))) = x.
- move=> x; rewrite Bytes64.tP => k kb.
  by rewrite Bytes64.get_of_list // Array64.get_to_list Array64.get_of_list.
rewrite !b64K hw9.
split; last first.
(* the trace: the mask of the comparison with the hash ver_hash *)
- rewrite /verify_leak hok' hzb /= hl4 hl7 /ver_hash /= hlh' /signer_commitment_spec.
  by rewrite hm6 hA hs5 hzs hc8 hc7 /vk_rho /sig_ct W13_eq.
(* the outcome, as in VerifyT *)
have hrho : Bytes32.of_list (take 32 (BytesPK.to_list (BytesPK.of_list (to_list vk))))
          = Bytes32.of_list (to_list (Array32.init (fun i => vk.[i]))).
- apply Bytes32.tP => k kb.
  do 2!(rewrite Bytes32.get_of_list //).
  rewrite get_to_list initiE 1:/# /=.
  rewrite nth_take 1,2:/# BytesPK.get_to_list /=.
  by rewrite BytesPK.get_of_list ?size_to_list -?pk_encE; smt(ge0_t1_enc).
have hct : BytesCT.init (fun i => sg.[i])
         = BytesCT.of_list (to_list (Array_ctilde.init (fun i => sg.[i]))).
- rewrite BytesCT.tP => i ib.
  rewrite BytesCT.initiE 1:/# BytesCT.get_of_list 1:/#.
  by rewrite get_to_list initiE /#.
have ht1 : t1_from_t1enc (Array_t1_enc.init (fun i => vk.[32 + i])) =
  KArray.init (fun (i : int) => SimpleBitUnpack (take 320 (drop (320 * i + 32)
       (BytesPK.to_list (BytesPK.of_list (to_list vk))))) 1023).
- rewrite /t1_from_t1enc.
  apply KArray.tP => k kb.
  rewrite !KArray.initiE; 1,2: smt(gt0_k).
  rewrite /= BytesPK.of_listK; 1: by rewrite size_to_list /#.
  congr; congr.
  have -> : to_list (Array_t1_enc.init (fun i => vk.[32 + i])) =
            drop 32 (to_list vk).
  + apply (eq_from_nth witness); 1: by rewrite size_to_list size_drop 1:/# size_to_list /#.
    move => i Hi.
    rewrite get_to_list Array_t1_enc.initiE /=;
      1: by move: Hi; rewrite size_to_list.
    by rewrite nth_drop 1:/# 1:/# get_to_list /#.
  by rewrite drop_drop 1,2:/#.
have htr : truncateu8 (W64.of_int (size ctx)) = W8.of_int (size ctx).
- by rewrite /truncateu8 W64.of_uintK (pmod_small _ W64.modulus) //; smt().
rewrite hlh /signer_commitment_spec hm6 hA hs5 hc8 hc7 hctx hmsg -hrho -hct ht1 htr W13_eq.
have -> /= : infnorm_lt (lifts_wpolylvec (lvec_unflatten256 signer_response{2})) (gamma1 - Beta).
- by apply (wpolylvec_infnorm_liftE _ _ gamma1_beta_bnd).
move: (H_ct _ _) => xx.
have -> : (BytesCT.init (fun i => sg.[i]) = xx) =
          (Array_ctilde.of_list witness (BytesCT.to_list xx) = Array_ctilde.init (fun i => sg.[i])).
- by rewrite eq_iff tP BytesCT.tP /=;split => H i ib; have := H i _;[ by smt() | rewrite get_of_list 1:/# BytesCT.get_to_list BytesCT.initiE 1:/# /= initiE /#  | by smt() | rewrite get_of_list 1:/# BytesCT.get_to_list BytesCT.initiE 1:/# /= initiE /# ].
by case: (Array_ctilde.of_list witness (BytesCT.to_list xx) = Array_ctilde.init (fun i => sg.[i]))
  => hx; rewrite hx //= hm1.
qed.

end VerifyT.
