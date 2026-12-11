require import AllCore List IntDiv RealExp.
from Jasmin require import JModel_x86 JLeakage.
from Spec require import GFq Rq Parameters MLDSA_W32_Rep Symmetric.
from CryptoSpecs require import Keccak1600_Spec.
from JazzEC require import Array2 Array32 Array64 Array128 Array256 Array320 Array416 WArray32.
require import Bindings.
require import BitEncoding.
require Leakage.
require BaseT PreludeT PolynomialT CommonNttT CommonModularT ErrorPolynomialT.
require RowVectorT ColumnVectorT MatrixAT ErrorVectorsT T0T T1T S1T S2T HashingT.

(* -------------------------------------------------------------------- *)
(* The key generation: the code computes the keys of the specification  *)
(* (keygen_derand_leak), and its trace is a function (keygen_leak) of   *)
(* the trace of the specification and of the public key.                *)
(* -------------------------------------------------------------------- *)
abstract theory KeygenT.

clone import BaseT.BaseT as B.
import S R MLDSAParams.
clone import PreludeT.PreludeT as PR with theory B <- B.
clone import PolynomialT.PolynomialT as PL with theory B <- B.
clone import CommonNttT.CommonNttT as CN with theory B <- B.
clone import CommonModularT.CommonModularT as CM with theory B <- B.
clone import ErrorPolynomialT.ErrorPolynomialT as EP with theory B <- B.
clone import RowVectorT.RowVectorT as RV with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CM <- CM.
clone import ColumnVectorT.ColumnVectorT as CV with
  theory B <- B, theory PR <- PR, theory PL <- PL, theory CN <- CN, theory CM <- CM.
clone import MatrixAT.MatrixAT as MA with theory B <- B, theory PR <- PR.
clone import ErrorVectorsT.ErrorVectorsT as EV with theory B <- B, theory PR <- PR.
clone import T0T.T0T as T0 with theory B <- B, theory PR <- PR.
clone import T1T.T1T as T1 with theory B <- B, theory PR <- PR.
clone import S1T.S1T as S1E with theory B <- B, theory PR <- PR, theory EP <- EP.
clone import S2T.S2T as S2E with theory B <- B, theory PR <- PR, theory EP <- EP.
clone import HashingT.HashingT as HS with theory B <- B.
import ES.

import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq.
import Array_pk_enc Array_sk_enc Array_s1_enc Array_s2_enc Array_t1_enc Array_t0_enc.

import BitChunking.

lemma size_kflatten_SimpleBitPack (v : W32.t Array_kpolys.t) b:
   1 <= b =>
    size (flatten (map (fun (p : poly) => SimpleBitPack p b) (to_list (liftu_wpolykvec (kvec_unflatten256 v))))) = kvec * (ilog 2 b + 1) * n %/ 8.
move => Hb.
rewrite (size_flatten_ctt ((ilog 2 b + 1) * n %/ 8)).
+ move => l; rewrite mapP => He;  elim He => p /= [# ? ->].
  rewrite size_SimpleBitPack /= /#.
by rewrite size_map size_to_list /#.
qed.

lemma size_lflatten_BitPack (v : W32.t Array_lpolys.t) b1 b2:
  1 <= (b1 + b2) =>
   size (flatten (map (fun (p : poly) => BitPack p b1 b2) (to_list (lifts_wpolylvec (lvec_unflatten256 v))))) = lvec *  (ilog 2 (b1 + b2) + 1) * n %/ 8.
move => Hb.
rewrite (size_flatten_ctt ((ilog 2 (b1 + b2) + 1) * n %/ 8)).
+ move => l; rewrite mapP => He;  elim He => p /= [# ? ->].
  rewrite size_BitPack /= /#.
by rewrite size_map size_to_list /#.
qed.

lemma size_kflatten_BitPack (v : W32.t Array_kpolys.t) b1 b2:
  1 <= (b1+b2) =>
   size (flatten (map (fun (p : poly) => BitPack p b1 b2) (to_list (lifts_wpolykvec (kvec_unflatten256 v))))) = kvec *  (ilog 2 (b1 + b2) + 1) * n %/ 8.
move => Hb.
rewrite (size_flatten_ctt ((ilog 2 (b1 + b2) + 1) * n %/ 8)).
+ move => l; rewrite mapP => He;  elim He => p /= [# ? ->].
  rewrite size_BitPack /= /#.
by rewrite size_map size_to_list /#.
qed.

lemma get256_init_32_8 (a : W8.t Array32.t) k:
   0 <= k < 32 =>
    (get256_direct (WArray32.init8 ("_.[_]" a)) 0 \bits8 k) = a.[k].
move => kb.
rewrite WArray32.get256E pack32E wordP => i ib.
rewrite /(\bits8) initiE 1:/# /= initiE 1:/# /= initiE 1:/# /= initiE 1:/# /#.
qed.

(* ================================================================== *)
(* __compute_t0_t1                                                      *)
(* Computes t = A*s1 + s2 (in coefficient domain), then Power2Round.   *)
(* Sequential: multiply_with_matrix_A → invNTT →                      *)
(*             add(s2) → conditionally_add_modulus → power2round       *)
(* Spec: (t1, t0) = Power2Round(invNTT(A*NTT(s1)) + s2)               *)
(* ================================================================== *)

lemma __compute_t0_t1_ll : islossless M.__compute_t0_t1.
proof.
proc.
wp; call column_vector____power2round_ll.
call column_vector____conditionally_add_modulus_ll.
call column_vector____add_ll.
call column_vector__invert_ntt_montgomery_ll.
call row_vector____multiply_with_matrix_A_ll.
by auto.
qed.

lemma __compute_t0_t1_correct
      (_mat : W32.t Array_klpolys.t) (_s1 : W32.t Array_lpolys.t) (_s2 : W32.t Array_kpolys.t)
      (_A : polymat) :
    hoare [ M.__compute_t0_t1 :
        matrix_A = _mat /\ s1 = _s1 /\ s2 = _s2 /\
        liftu_wpolymat (mat_unflatten256 _mat) = _A /\
        wpolymat_urng (mat_unflatten256 _mat) q /\
        wpolylvec_ntt_orng (lvec_unflatten256 _s1) /\
        wpolykvec_srng (kvec_unflatten256 _s2) (Eta) (Eta)
        ==>
        (liftu_wpolykvec (kvec_unflatten256 res.`1),
         lifts_wpolykvec (kvec_unflatten256 res.`2)) =
          Power2Round (invnttv (ntt_mulmxv _A
                        (lifts_wpolylvec (lvec_unflatten256 _s1)))
                       + lifts_wpolykvec (kvec_unflatten256 _s2)) /\
        wpolykvec_urng (kvec_unflatten256 res.`1) (2^(23-d)) /\
        wpolykvec_srng (kvec_unflatten256 res.`2) (2^(d-1) - 1) (2^(d-1))
    ].
proof.
have Hbound := invntt_obound_add_eta_le.
proc.
ecall (column_vector____power2round_correct t).
ecall (column_vector____conditionally_add_modulus_correct t).
ecall (column_vector____add_correct t _s2 invntt_obound Eta).
ecall (column_vector__invert_ntt_montgomery_correct t).
ecall (row_vector____multiply_with_matrix_A_correct _mat _s1).
auto => /> Hurng_mat Horng_s1 Hsrng_s2.
move => _ result Hlifts_mul Hsrng_mul.
split; first by apply wpolykvec_bmul_orng_intt_irng.
move => _ result1 Hlifts_invntt Hsrng_invntt.
split; 1: smt().
move => _ result2 Hlifts_add Hsrng_add.
split;
  first by apply (wpolykvec_srng_widen _ (invntt_obound + Eta) (invntt_obound + Eta) (q-1) (q-1)); smt().
move => _ result3 Hlifts_cond Hurng_cond.
move => result4 Ht1_eq Hurng_t1 Ht0_eq Hsrng_t0.
have Heq3 := wpolykvec_urng_lifts_eq_liftu _ Hurng_cond.
have Hchain :
  invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 _mat))
                      (lifts_wpolylvec (lvec_unflatten256 _s1)))
  + lifts_wpolykvec (kvec_unflatten256 _s2)
  = liftu_wpolykvec (kvec_unflatten256 result3).
+ by rewrite -Hlifts_mul -Hlifts_invntt -Hlifts_add -Hlifts_cond Heq3.
rewrite Hchain.
rewrite /Power2Round /=.
by split; [exact Ht1_eq | exact Hurng_t1].
qed.

lemma __compute_t0_t1_ph
      (_mat : W32.t Array_klpolys.t) (_s1 : W32.t Array_lpolys.t) (_s2 : W32.t Array_kpolys.t) :
    phoare [ M.__compute_t0_t1 :
        matrix_A = _mat /\ s1 = _s1 /\ s2 = _s2 /\
        wpolymat_urng (mat_unflatten256 _mat) q /\
        wpolylvec_ntt_orng (lvec_unflatten256 _s1) /\
        wpolykvec_srng (kvec_unflatten256 _s2) (Eta) (Eta)
        ==>
        (liftu_wpolykvec (kvec_unflatten256 res.`1),
         lifts_wpolykvec (kvec_unflatten256 res.`2)) =
          Power2Round (invnttv (ntt_mulmxv (liftu_wpolymat (mat_unflatten256 _mat))
                        (lifts_wpolylvec (lvec_unflatten256 _s1)))
                       + lifts_wpolykvec (kvec_unflatten256 _s2)) /\
        wpolykvec_urng (kvec_unflatten256 res.`1) (2^(23-d)) /\
        wpolykvec_srng (kvec_unflatten256 res.`2) (2^(d-1) - 1) (2^(d-1))
    ] = 1%r
  by conseq __compute_t0_t1_ll
       (__compute_t0_t1_correct _mat _s1 _s2 (liftu_wpolymat (mat_unflatten256 _mat))).

(* the verification key written by the code: rho, then the encoding of t1 *)
lemma pk_layout (rho : Bytes32.t) (a : W8.t Array32.t) (vk : W8.t Array_pk_enc.t)
    (rr3 : W8.t Array_t1_enc.t) (t1 : W32.t Array_kpolys.t) :
  (forall k, 0 <= k < 32 => a.[k] = nth witness (Bytes32.to_list rho) k) =>
  t1_unflatten rr3 =
    KArray.map (fun (p : poly) => Array320.of_list witness (SimpleBitPack p b_t1))
      (liftu_wpolykvec (kvec_unflatten256 t1)) =>
  Bytes32.to_list rho ++
    flatten (map (fun (p : poly) => SimpleBitPack p 1023)
      (KArray.to_list (liftu_wpolykvec (kvec_unflatten256 t1)))) =
  to_list (Array_pk_enc.init (fun i =>
    if 32 <= i < 32 + t1_enc then rr3.[i - 32]
    else (Array_pk_enc.init (WArray_pk_enc.get8 (WArray_pk_enc.set256_direct
             (WArray_pk_enc.init8 (fun j => vk.[j])) 0
             (get256_direct (WArray32.init8 (fun j => a.[j])) 0)))).[i])).
proof.
move=> Ha Hrr3; have ? := ge0_t1_enc; have ? : pk_enc = 32 + t1_enc by done.
have Ht1 : kvec * 10 * n %/ 8 = t1_enc.
+ by rewrite /t1_enc (: kvec * 10 * n = kvec * 320 * 8) 1:#ring mulzK.
apply (eq_from_nth witness).
+ by rewrite size_cat Bytes32.size_to_list size_kflatten_SimpleBitPack 1:// size_to_list /= Ht1.
move=> k; rewrite size_cat Bytes32.size_to_list size_kflatten_SimpleBitPack 1:// /= Ht1 => Hk.
rewrite Array_pk_enc.initiE 1:/# /= nth_cat Bytes32.size_to_list /=.
case (k < 32) => ?.
+ rewrite ifF 1:/# Array_pk_enc.initiE 1:/# /= WArray_pk_enc.get8_set256_directE 1,2:/#.
  by rewrite ifT 1:/# /= get256_init_32_8 1:/# Ha 1:/#.
rewrite ifT 1:/# (nth_flatten witness 320).
+ rewrite allP => x; rewrite mapP => He; elim He => p /= [# ? ->].
  by rewrite size_SimpleBitPack /#.
rewrite (nth_map witness) /=; 1: by rewrite size_to_list /t1_enc /#.
move: Hrr3; rewrite (t1_unflatteniE rr3) 1:/# => ->.
rewrite mapiE 1:/# /= mapiE 1:/# /= get_of_list 1:/#.
by rewrite /liftu_wpolykvec KArray.mapiE 1:/#.
qed.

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

op pat_of (d : Leakage.decl) : bool list = map (fun x => decl_int x <> 0) (decl_list d).

(* -------------------------------------------------------------------- *)
(* The trace of the code as a function of the spec trace and output:    *)
(* rho, ExpandS, the public key                                         *)
op keygen_leak (l : Leakage.leakage) (pk : BytesPK.t) : leakages =
  Leak_arrW8 (bytes_of (head (Leakage.Int 0) l)) ::
  ev_leak (map pat_of (behead l)) ++ [Leak_arrW8 (BytesPK.to_list pk)].

(* ExpandS: the patterns of its l + k polynomials, in nonce order       *)
op seedS (rho : Bytes64.t) (r : int) : W8.t list = Bytes64.to_list rho ++ IntegerToBytes r 2.

lemma ExpandSL_h (_rho : Bytes64.t) :
  hoare [ ExpandSL(MLDSA_XOFS).sample : rho = _rho ==>
          res.`2 = flatten (map (fun r => accept_leak (lpat (seedS _rho r))) (iota_ 0 (lvec + kvec))) ].
proof.
have hseed : forall r, Bytes66.to_list (Bytes66.of_list (Bytes64.to_list _rho ++ IntegerToBytes r 2))
                       = seedS _rho r.
- by move=> r; rewrite Bytes66.of_listK // size_cat Bytes64.size_to_list size_IntegerToBytes.
proc.
while (rho = _rho /\ 0 <= r <= kvec
  /\ sl = flatten (map (fun r => accept_leak (lpat (seedS _rho r))) (iota_ 0 (lvec + r)))).
- wp; ecall (RejBoundedPolyL_h rhop); auto => &hr [#] -> h0 _ -> hlt r0 -> /=.
  by rewrite hseed (_ : lvec + (r{hr} + 1) = (lvec + r{hr}) + 1) 1:#ring
       (flatten_iotaS _ (lvec + r{hr})) 1:#smt:(gt0_l) /= addzC; smt().
wp; while (rho = _rho /\ 0 <= r <= lvec
  /\ sl = flatten (map (fun r => accept_leak (lpat (seedS _rho r))) (iota_ 0 r))).
- wp; ecall (RejBoundedPolyL_h rhop); auto => &hr [#] -> h0 _ -> hlt r0 -> /=.
  by rewrite hseed (flatten_iotaS _ r{hr}) //; smt().
auto => />; split; 1: by rewrite iota0 //; smt(gt0_l).
move=> r1 h1 h2 h3; split; 1: by rewrite (_ : r1 = lvec) 1:/#; smt(gt0_k).
by move=> r2 h4 h5 h6; rewrite (_ : r2 = kvec) 1:/#.
qed.

(* -------------------------------------------------------------------- *)
(* The trace of the specification, decoded                              *)
lemma bytes_ofE (l : W8.t list) : bytes_of (bytes_decl l) = l.
proof.
rewrite /bytes_of /bytes_decl /= -map_comp.
by rewrite (eq_map _ idfun) ?map_id // => b; rewrite /(\o) /= W8.to_uintK.
qed.

lemma pat_ofE (p : bool list) :
  pat_of (Leakage.List (map (fun b => Leakage.Int (b2i b)) p)) = p.
proof.
rewrite /pat_of /= -map_comp (eq_map _ idfun) ?map_id // => b.
by rewrite /(\o) /idfun /b2i /=; case: b.
qed.

lemma keygen_leakE (rho : Bytes32.t) (f : int -> bool list) (l : int list) (pk : BytesPK.t) :
  keygen_leak (rho_leak rho ++ flatten (map (fun r => accept_leak (f r)) l)) pk
  = Leak_arrW8 (Bytes32.to_list rho) :: ev_leak (map f l) ++ [Leak_arrW8 (BytesPK.to_list pk)].
proof.
rewrite /keygen_leak /rho_leak /= bytes_ofE; split => //; congr; congr.
elim: l => //= r l ih; rewrite flatten_cons /accept_leak /= pat_ofE.
by move: ih; rewrite /accept_leak => ->.
qed.

(* -------------------------------------------------------------------- *)
(* The specification: ExpandSL computes expandS, with its trace          *)
lemma ExpandSL_ph (_rho : Bytes64.t) :
  phoare [ ExpandSL(MLDSA_XOFS).sample : rho = _rho ==>
     res.`1 = expandS _rho
  /\ res.`2 = flatten (map (fun r => accept_leak (lpat (seedS _rho r))) (iota_ 0 (lvec + kvec))) ] = 1%r.
proof.
have ll : islossless ExpandSL(MLDSA_XOFS).sample.
- bypr => &m _.
  rewrite -(_ : Pr[ExpandS(MLDSA_XOFS).sample(rho{m}) @ &m : true] = 1%r).
  + byphoare (: arg = rho{m} ==> true) => //.
    by proc*; call (ExpandS_correct rho{m}); auto.
  by byequiv (ExpandSL_eq MLDSA_XOFS).
conseq ll (_ : rho = _rho ==> res.`1 = expandS _rho
  /\ res.`2 = flatten (map (fun r => accept_leak (lpat (seedS _rho r))) (iota_ 0 (lvec + kvec)))) => //.
conseq (_ : rho = _rho ==> res.`1 = expandS _rho) (ExpandSL_h _rho) => //.
conseq (ExpandSL_eq MLDSA_XOFS) (_ : rho = _rho ==> res = expandS _rho).
- by move=> &1 h; exists XOFS_state.pos{1} XOFS_state.seed{1} arg{1}.
- by move=> &1 &2 [-> _].
by conseq (ExpandS_correct _rho).
qed.

(* ==================================================================== *)
(* The key generation, correctness and trace in one equivalence         *)
(* ==================================================================== *)
lemma keygen_internal_correct :
    equiv [ MLDSA(MLDSA_XOFA, MLDSA_XOFS, MLDSA_XOF_SIB, SIB_RO).keygen_derand_leak ~ M.__keygen_internal :
       arg{1} = Bytes32.of_list (to_list arg{2}.`3)
     ==>
       res{1}.`1.`2 = BytesPK.of_list (to_list res{2}.`2) /\
       res{1}.`1.`1 = BytesSK.of_list (to_list res{2}.`3) /\
       res{2}.`1 = keygen_leak res{1}.`2 res{1}.`1.`2
   ].
proof.
proc => /=.
inline {2} M.__encode_s1_into_signing_key M.__encode_s2_into_signing_key.
wp.
seq 0 14 : (#pre /\ leak{2} = []); 1: by wp.
(* expanding seeds *)
sp 3 0.
seq 0 1 : (#pre /\
 prf_output{2} =
   Array128.of_list witness (Bytes32.to_list rho{1} ++ Bytes64.to_list rhop{1} ++ Bytes32.to_list _K{1})).
  wp; ecall {2} (HS.keygen_prf_correct randomness{2}).
  skip => /> &1.
  congr; rewrite !Bytes32.of_listK.
  + by rewrite size_to_list.
  + by rewrite size_take 1:/# Keccak1600_Spec.size_SHAKE256 /#.
  + by rewrite size_to_list.
  + by rewrite size_drop 1:/# Keccak1600_Spec.size_SHAKE256 /#.
  rewrite !Bytes64.of_listK.
  + by rewrite size_take 1:/# size_drop 1:/# Keccak1600_Spec.size_SHAKE256 /#.
  rewrite -takeD 1,2:/# /= cat_take_drop !Bytes34.of_listK.
  + by rewrite size_cat size_to_list /=.
  by [].
(* expanding A; rho is declassified *)
sp.
seq 1 1 : (leakage{1} = rho_leak rho{1}
  /\ prf_output{2} = Array128.of_list witness (Bytes32.to_list rho{1} ++ Bytes64.to_list rhop{1} ++ Bytes32.to_list _K{1})
  /\ seed_for_matrix_A{2} = Array32.init (fun i => prf_output{2}.[0 + i])
  /\ leak{2} = [Leak_arrW8 (to_list seed_for_matrix_A{2})]
  /\ liftu_wpolymat (mat_unflatten256 matrix_A{2}) = _A{1}
  /\ wpolymat_urng (mat_unflatten256 matrix_A{2}) q).
+ wp; ecall{1} (ExpandA_correct rho{1}).
  ecall{2} (MA.matrix_A_correct seed_for_matrix_A{2}).
  auto => />.
  move=> &2 r -> _.
  congr; apply Bytes32.tP => k kb.
  rewrite Bytes32.get_of_list 1:/# get_to_list initiE 1:/# get_of_list 1:/# nth_cat ifT.
  + by rewrite size_cat;smt(Bytes32.size_to_list).
  by rewrite nth_cat ifT;smt(Bytes32.size_to_list).
seq 0 2 : (#pre
     /\ seed_for_error_vectors{2} = Array64.of_list witness (Bytes64.to_list rhop{1})
     /\ seed_for_signing{2} = Array32.of_list witness (Bytes32.to_list _K{1})).
+ auto => &1 &2 hp; split; 1: exact hp.
  have [#] _ -> _ _ _ _ := hp.
  by split; rewrite tP => k kb; rewrite initiE 1:/# /= get_of_list 1:/# get_of_list 1:/# !nth_cat ?size_cat ?Bytes32.size_to_list ?Bytes64.size_to_list /#.
(* expanding s1 and s2: ExpandS and its trace                          *)
seq 3 2 : (
     prf_output{2} = Array128.of_list witness (Bytes32.to_list rho{1} ++ Bytes64.to_list rhop{1} ++ Bytes32.to_list _K{1})
  /\ seed_for_matrix_A{2} = Array32.init (fun i => prf_output{2}.[0 + i])
  /\ liftu_wpolymat (mat_unflatten256 matrix_A{2}) = _A{1}
  /\ wpolymat_urng (mat_unflatten256 matrix_A{2}) q
  /\ seed_for_error_vectors{2} = Array64.of_list witness (Bytes64.to_list rhop{1})
  /\ seed_for_signing{2} = Array32.of_list witness (Bytes32.to_list _K{1})
  /\ lifts_wpolylvec (lvec_unflatten256 s1{2}) = s1{1}
  /\ wpolylvec_srng (lvec_unflatten256 s1{2}) Eta Eta
  /\ lifts_wpolykvec (kvec_unflatten256 s2{2}) = s2{1}
  /\ wpolykvec_srng (kvec_unflatten256 s2{2}) Eta Eta
  /\ leakage{1} = rho_leak rho{1}
       ++ flatten (map (fun r => accept_leak (lpat (seedS rhop{1} r))) (iota_ 0 (lvec + kvec)))
  /\ leak{2} = [Leak_arrW8 (to_list seed_for_matrix_A{2})]
       ++ ev_leak (map (fun r => lpat (to_list seed_for_error_vectors{2} ++ W2u8.to_list (W16.of_int r)))
                       (iota_ 0 (lvec + kvec)))).
+ wp; ecall{1} (ExpandSL_ph rhop{1}).
  ecall{2} (EV.error_vectors_correct seed_for_error_vectors{2}).
  auto => &1 &2 [#] hlk hprf hsa hlA hA hleak hev hsg r [#] hr1 hr2 hr3 hr4 hr5 r0 [hs hsl].
  have hrho : Bytes64.of_list (to_list seed_for_error_vectors{2}) = rhop{1}.
  - by rewrite hev; apply Bytes64.tP => k kb; rewrite Bytes64.get_of_list 1:/# get_to_list get_of_list /#.
  move: hr2 hr4; rewrite hrho => hr2 hr4.
  rewrite hprf hsa hlA hA hev hsg hr2 hr3 hr4 hr5 hs /= hlk hsl hleak hr1 /=.
  by rewrite hsa hprf hev.
(* the rest: t = A s1 + s2, the encodings, the hash of the public key   *)
wp; ecall {2} (T0.t0_encode_ph t0{2}).
wp; ecall {2} (HS.hash_verification_key_correct verification_key_pointer_copy{2}).
wp; ecall {2} (T1.t1_encode_ph t1{2}).
wp; ecall {2} (__compute_t0_t1_ph matrix_A{2} s1{2} s2{2}).
wp; ecall {2} (RV.row_vector__ntt_ph s1{2}).
wp; ecall {2} (S2E.s2_encode_ph s20{2}).
wp; ecall {2} (S1E.s1_encode_ph s10{2}).
wp; ecall {1} (skEncode_corr rho{1} _K{1} tr{1} s1{1} s2{1} t0{1}).
wp; ecall {1} (pkEncode_corr rho{1} t1{1}).
auto => &1 &2 [#] hprf hsa hlA hA hev hsg hs1 hs1r hs2 hs2r hlk hleak.
move=> tpl rpk hrpk rsk hrsk.
split; 1: exact hs1r.
move=> _ r1 [hr1 _].
split; 1: exact hs2r.
move=> _ r2 [hr2 _].
split.
- by apply wpolylvec_srng_ntt_irng; apply (wpolylvec_srng_widen _ Eta Eta (q-1) (q-1)); smt(param_sets).
move=> _ r3 [hr3 hr3o].
split; 1: by rewrite hA hr3o hs2r.
move=> _ [r4a r4b] /= [hpair [hu4 hs4]].
split; 1: by [].
move=> _ r5 hr5.
move=> r6 hr6.
split; 1: by [].
move=> _ r7 hr7.
move: hpair; rewrite hlA hr3 hs1 hs2 -/tpl => htpl.
rewrite /SLH64.protect_ptr /=.
have ht1 : tpl.`1 = liftu_wpolykvec (kvec_unflatten256 r4a) by rewrite -htpl.
have ht0 : tpl.`2 = lifts_wpolykvec (kvec_unflatten256 r4b) by rewrite -htpl.
pose a := Array32.init (fun j => (Array128.of_list witness
    (Bytes32.to_list rho{1} ++ Bytes64.to_list rhop{1} ++ Bytes32.to_list _K{1})).[j]).
have Ha : forall k, 0 <= k < 32 => a.[k] = nth witness (Bytes32.to_list rho{1}) k.
- move=> k hk; rewrite /a initiE 1:// /= get_of_list 1:/# nth_cat ifT.
  + by rewrite size_cat; smt(Bytes32.size_to_list).
  by rewrite nth_cat ifT; smt(Bytes32.size_to_list).
have hsa' : seed_for_matrix_A{2} = a by rewrite hsa hprf.
rewrite hsa'.
rewrite /SLH64.protect_ptr /SLH64.protect_ptr /SLH64.protect_ptr /SLH64.protect_ptr /= hr6.
(* the public key: rho, then the encoding of t1 *)
have hvk := pk_layout rho{1} a verification_key{2} r5 r4a Ha hr5.
rewrite -hvk.
rewrite hrsk hrpk ht1 ht0 -hs1 -hs2.
split => //.
split; last first.
(* the trace: rho, the patterns of ExpandS, the public key *)
- rewrite hleak hlk keygen_leakE hvk BytesPK.of_listK.
  + by rewrite Array_pk_enc.size_to_list; have := ge0_pk_enc; smt(HS.pk_encE).
  have hra : to_list seed_for_matrix_A{2} = Bytes32.to_list rho{1}.
  + rewrite hsa'; apply (eq_from_nth witness); 1: by rewrite Array32.size_to_list Bytes32.size_to_list.
    by move=> k; rewrite Array32.size_to_list => hk; rewrite Array32.get_to_list Ha.
  have hre : to_list seed_for_error_vectors{2} = Bytes64.to_list rhop{1}.
  + by rewrite hev Array64.of_listK // Bytes64.size_to_list.
  rewrite hra hre /=; congr; congr.
  apply/eq_in_map => i /mem_iota hi.
  by rewrite /= /seedS IntegerToBytes2E //; smt(param_sets).
(* the signing key *)
  congr.
  (* the sizes of the parts of the signing key *)
  have Hnb : ilog 2 (Eta + Eta) + 1 = noise_bits.
  + have [] -> : Eta = 2 \/ Eta = 4 by smt(param_sets).
    + by rewrite (: 2 + 2 = 2 ^ 2) 1:// ilog_powK.
    by rewrite (: 4 + 4 = 2 ^ 3) 1:// ilog_powK.
  have He : (ilog 2 (Eta + Eta) + 1) * n %/ 8 = eta_enc.
  + by rewrite Hnb /eta_enc (: noise_bits * n = 32 * noise_bits * 8) 1:#ring mulzK.
  have Hs1 : lvec * (ilog 2 (Eta + Eta) + 1) * n %/ 8 = s1_enc.
  + by rewrite Hnb /s1_enc /eta_enc (: lvec * noise_bits * n = lvec * (32 * noise_bits) * 8)
       1:#ring mulzK.
  have Hs2 : kvec * (ilog 2 (Eta + Eta) + 1) * n %/ 8 = s2_enc.
  + by rewrite Hnb /s2_enc /eta_enc (: kvec * noise_bits * n = kvec * (32 * noise_bits) * 8)
       1:#ring mulzK.
  have Ht0 : kvec * (ilog 2 (4095 + 4096) + 1) * n %/ 8 = t0_enc.
  + by rewrite /t0_enc /= (: kvec * d * n = kvec * 416 * 8) 1:#ring mulzK.
  have ? := ge0_s1_enc; have ? := ge0_s2_enc; have ? := ge0_t0_enc.
  have Sz1 : size (flatten (map (fun (p : poly) => BitPack p Eta Eta)
                  (to_list (lifts_wpolylvec (lvec_unflatten256 s1{2}))))) = s1_enc.
  + by rewrite size_lflatten_BitPack 1:#smt:(gt0_eta) Hs1.
  have Sz2 : size (flatten (map (fun (p : poly) => BitPack p Eta Eta)
                  (to_list (lifts_wpolykvec (kvec_unflatten256 s2{2}))))) = s2_enc.
  + by rewrite size_kflatten_BitPack 1:#smt:(gt0_eta) Hs2.
  have Sz0 : size (flatten (map (fun (p : poly) => BitPack p 4095 4096)
                  (to_list (lifts_wpolykvec (kvec_unflatten256 r4b))))) = t0_enc.
  + by rewrite size_kflatten_BitPack 1:// Ht0.
  apply (eq_from_nth witness).
  + rewrite !size_cat !Bytes32.size_to_list Bytes64.size_to_list Array_sk_enc.size_to_list /=.
    by rewrite Sz1 Sz2 Sz0 /sk_enc; ring.
  move => i; rewrite !size_cat !Bytes32.size_to_list Bytes64.size_to_list Sz1 Sz2 Sz0 => Hi.
  have Hsk : 0 <= i < sk_enc by rewrite /sk_enc /#.
  have ? : 128 <= sk_enc by rewrite /sk_enc /#.
  rewrite !nth_cat !size_cat !Bytes32.size_to_list Bytes64.size_to_list Sz1 Sz2.
  rewrite Array_sk_enc.get_to_list !(Array_sk_enc.initiE _ i Hsk) /=.
  rewrite !(Array_sk_enc.initiE _ i Hsk) /=.
  rewrite (: lvec * eta_enc = s1_enc) // (: kvec * eta_enc = s2_enc) //.
  (* t0 *)
  case (i < 128 + s1_enc + s2_enc) => ?; last first.
  + rewrite ifT 1:/#.
    move : hr7; rewrite (t0_unflatteniE r7) 1:/# => ->.
    rewrite mapiE 1:#smt:(blk_idx) /= get_of_list 1:#smt:(blk_idx) (nth_flatten witness 416).
    + rewrite allP => x; rewrite mapP => Hx; elim Hx => p /= [# ? ->].
      by rewrite size_BitPack /#.
    by rewrite (nth_map witness) /=; rewrite ?size_to_list; smt(blk_idx).
  (* s2 *)
  case (i < 128 + s1_enc) => ?; last first.
  + rewrite ifF 1:/# ifF 1:/# (Array_sk_enc.initiE _ i Hsk) /= ifT 1:/#.
    have [Hq Hr] := blk_idx kvec eta_enc (i - (128 + s1_enc)) gt0_eta_enc _.
    + by rewrite -/s2_enc /#.
    move : hr2; rewrite (s2_unflatteniE r2) 1:/# => ->.
    rewrite KArray.mapiE 1:// /= Array_eta_enc.get_of_list 1:// (nth_flatten witness eta_enc).
    + rewrite allP => x; rewrite mapP => Hx; elim Hx => p /= [# ? ->].
      by rewrite size_BitPack 1:#smt:(gt0_eta) He.
    by rewrite (nth_map witness) /=; rewrite ?size_to_list.
  (* s1 *)
  case (i < 128) => ?; last first.
  + rewrite ifF 1:/# ifF 1:/# (Array_sk_enc.initiE _ i Hsk) /= ifF 1:/#.
    rewrite (Array_sk_enc.initiE _ i Hsk) /= ifT 1:/#.
    have [Hq Hr] := blk_idx lvec eta_enc (i - 128) gt0_eta_enc _; 1: by rewrite -/s1_enc /#.
    move : hr1; rewrite (s1_unflatteniE r1) 1:/# => ->.
    rewrite LArray.mapiE 1:// /= Array_eta_enc.get_of_list 1:// (nth_flatten witness eta_enc).
    + rewrite allP => x; rewrite mapP => Hx; elim Hx => p /= [# ? ->].
      by rewrite size_BitPack 1:#smt:(gt0_eta) He.
    by rewrite (nth_map witness) /=; rewrite ?size_to_list.
  (* tr *)
  case (i < 64) => ?; last first.
  + rewrite /SLH64.protect_ptr hsa' -hvk.
    by rewrite ifF 1:/# ifT 1:/# Array64.get_of_list 1:/# Bytes64.get_to_list.
  (* rho, K *)
  case (i < 32) => H32 /=;
    rewrite ifF 1:/# ifF 1:/# (Array_sk_enc.initiE _ i Hsk) /= ifF 1:/#;
    rewrite (Array_sk_enc.initiE _ i Hsk) /= ifF 1:/#;
    rewrite (Array_sk_enc.initiE _ i Hsk) /= WArray_sk_enc.get8_set256_directE 1,2:/#; last first.
  + by rewrite ifT 1:/# /= get256_init_32_8 1:/# hsg Array32.get_of_list 1:/# Bytes32.get_to_list.
  rewrite ifF 1:/# /WArray_sk_enc.get8 WArray_sk_enc.initiE 1:/# /= (Array_sk_enc.initiE _ i Hsk) /=.
  rewrite WArray_sk_enc.get8_set256_directE 1,2:/# ifT 1:/# /= get256_init_32_8 1:/#.
  by rewrite -Bytes32.get_to_list -(Ha i) 1:/#.
qed.

end KeygenT.
