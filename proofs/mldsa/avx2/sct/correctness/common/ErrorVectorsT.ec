require import AllCore List IntDiv.
from Jasmin require import JModel_x86 JLeakage.
from Spec require import GFq Rq Parameters MLDSA_W32_Rep.
from JazzEC require import Array64 Array256.
require BaseT PreludeT ErrorSamplerT.

(* -------------------------------------------------------------------- *)
(* The sampler of the secret vectors s1 and s2 (ExpandS). The l + k     *)
(* polynomials are sampled four lanes at a time, at the separators      *)
(* 0, 1, ..., l + k - 1; the last batch drops its unused lanes. Its     *)
(* trace is the sequence of the traces of the batches.                  *)
(* -------------------------------------------------------------------- *)
abstract theory ErrorVectorsT.

clone import BaseT.BaseT as B.
import S R MLDSAParams.
clone import PreludeT.PreludeT as PR with theory B <- B.
clone import ErrorSamplerT.ErrorSamplerT as ES with theory B <- B, theory PR <- PR.

import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq.
import Array_lpolys Array_kpolys.

(* the polynomial at separator j: the specification's RejBoundedPoly    *)
op Spoly_ok (rho_ : W8.t Array64.t) (j : int) (p : W32.t Array256.t) =
     lifts_wpoly p
     = rejBoundedPoly (Bytes66.of_list (to_list rho_ ++ W2u8.to_list (W16.of_int j)))
  /\ wpoly_srng Eta Eta p.

(* -------------------------------------------------------------------- *)
(* The vectors: window r of s1 is the polynomial at separator r, window *)
(* r of s2 the one at separator l + r                                   *)
op s1_ok (rho_ : W8.t Array64.t) (s1 : W32.t Array_lpolys.t) (k : int) =
  forall r, 0 <= r < k => Spoly_ok rho_ r (lvec_unflatten256 s1).[r].

op s2_ok (rho_ : W8.t Array64.t) (s2 : W32.t Array_kpolys.t) (k : int) =
  forall r, 0 <= r < k => Spoly_ok rho_ (lvec + r) (kvec_unflatten256 s2).[r].

lemma s1_ok0 rho_ s1 : s1_ok rho_ s1 0.
proof. by rewrite /s1_ok => /#. qed.

lemma s2_ok0 rho_ s2 : s2_ok rho_ s2 0.
proof. by rewrite /s2_ok => /#. qed.

lemma s1_ok_write rho_ s1 (f : W32.t Array256.t) (b k : int) :
  b = 256 * k => 0 <= k < lvec =>
  s1_ok rho_ s1 k => Spoly_ok rho_ k f =>
  s1_ok rho_
    (Array_lpolys.init (fun i => if b <= i < b + 256 then f.[i - b] else s1.[i])) (k + 1).
proof.
move=> -> rgk hs hf; rewrite /s1_ok => r rgr.
rewrite lvec_unflatten256_writeback_iE 1:/# 1:/#.
case: (r = 256 * k %/ 256) => [hr|hr]; first by have -> : r = k by smt().
by have := hs r _; smt().
qed.

lemma s2_ok_write rho_ s2 (f : W32.t Array256.t) (b k : int) :
  b = 256 * k => 0 <= k < kvec =>
  s2_ok rho_ s2 k => Spoly_ok rho_ (lvec + k) f =>
  s2_ok rho_
    (Array_kpolys.init (fun i => if b <= i < b + 256 then f.[i - b] else s2.[i])) (k + 1).
proof.
move=> -> rgk hs hf; rewrite /s2_ok => r rgr.
rewrite kvec_unflatten256_writeback_iE 1:/# 1:/#.
case: (r = 256 * k %/ 256) => [hr|hr]; first by have -> : r = k by smt().
by have := hs r _; smt().
qed.

(* -------------------------------------------------------------------- *)
(* The trace of the batches                                             *)
lemma map_iota_shift ['a] (g : int -> 'a) (k m : int) :
  map (fun i => g (k + i)) (iota_ 0 m) = map g (iota_ k m).
proof. by rewrite -{2}(addz0 k) (iota_addl k 0) -map_comp. qed.

(* the batches of the parameter sets                                    *)
lemma ev_leak8 (f : int -> bool list) :
  ev_leak (map f (iota_ 0 8)) = lanes_leak (map f (iota_ 0 4)) ++ lanes_leak (map f (iota_ 4 4)).
proof.
by rewrite /ev_leak /batches size_map size_iota /= /mkseq -!iotaredE /= !flatten_cons flatten_nil cats0 ?catA.
qed.

lemma ev_leak11 (f : int -> bool list) :
  ev_leak (map f (iota_ 0 11))
  = lanes_leak (map f (iota_ 0 4)) ++ lanes_leak (map f (iota_ 4 4)) ++ lanes_leak (map f (iota_ 8 3)).
proof.
by rewrite /ev_leak /batches size_map size_iota /= /mkseq -!iotaredE /= !flatten_cons flatten_nil cats0 ?catA.
qed.

lemma ev_leak15 (f : int -> bool list) :
  ev_leak (map f (iota_ 0 15))
  = lanes_leak (map f (iota_ 0 4)) ++ lanes_leak (map f (iota_ 4 4)) ++
    lanes_leak (map f (iota_ 8 4)) ++ lanes_leak (map f (iota_ 12 3)).
proof.
by rewrite /ev_leak /batches size_map size_iota /= /mkseq -!iotaredE /= !flatten_cons flatten_nil cats0 ?catA.
qed.

(* the four-lane core samples the first n = 3 or 4 lanes                *)
lemma error_4x____sample_polynomials_ll : islossless M.error_4x____sample_polynomials.
proof.
proc*; exlim rho_prime, starting_domain_separator, polynomials => rho_ ds0 n.
by call (error_4x____sample_polynomialsP rho_ ds0 n); auto.
qed.

lemma sample_polynomials_4xH (rho_ : W8.t Array64.t) (ds0 n : int) :
  n = 3 \/ n = 4 =>
  hoare [ M.error_4x____sample_polynomials :
      rho_prime = rho_ /\ starting_domain_separator = W16.of_int ds0 /\ polynomials = n
    ==>
      res.`1 = lanes_leak (map (fun i => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int ds0 + W16.of_int i)))
                               (iota_ 0 n))
   /\ forall i, 0 <= i < n =>
        Spoly_ok rho_ (ds0 + i) (nth witness [res.`2; res.`3; res.`4; res.`5] i) ].
proof.
move=> hn; have hnl : nlanes n = n by rewrite /nlanes /#.
conseq (: _ ==>
     res.`1 = lanes_leak (map (fun i => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int ds0 + W16.of_int i)))
                              (iota_ 0 (nlanes n)))
  /\ forall i, 0 <= i < nlanes n =>
       nth witness [res.`2; res.`3; res.`4; res.`5] i = Spoly rho_ (W16.of_int ds0 + W16.of_int i)).
- move=> &hr _ r; rewrite hnl => -[-> h] i rgi.
  by rewrite /Spoly_ok (h i rgi) -W16.of_intD Spoly_specE Spoly_srng.
by conseq (error_4x____sample_polynomialsP rho_ (W16.of_int ds0) n).
qed.

lemma lanes_mapE (rho_ : W8.t Array64.t) (ds0 n : int) :
  map (fun i => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int ds0 + W16.of_int i))) (iota_ 0 n)
  = map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ ds0 n).
proof.
rewrite -(map_iota_shift (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r)))).
by congr; apply fun_ext => i /=.
qed.

(* -------------------------------------------------------------------- *)
(* The batches: the windows filled so far (s1_ok, s2_ok) and the trace  *)
(* of the batches so far                                                *)
lemma sample____error_vectorsP (rho_ : W8.t Array64.t) :
  hoare [ M.sample____error_vectors : rho_prime = rho_ ==>
       res.`1 = ev_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r)))
                             (iota_ 0 (lvec + kvec)))
    /\ s1_ok rho_ res.`2 lvec /\ s2_ok rho_ res.`3 kvec ].
proof.
have hp := param_sets.
proc; sp.
case @[ambient] (lvec = 4) => hl4.
- have hk4 : kvec = 4 by smt().
  rcondt 1; 1: by auto.
  seq 12 : (leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
                ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4))
            /\ s1_ok rho_ s1 4 /\ s2_ok rho_ s2 4); last first.
  + rcondf 1; 1: by auto => /#.
    rcondf 1; 1: by auto => /#.
    by skip; rewrite hl4 hk4 /= ev_leak8.
  seq 6 : (rho_prime = rho_
           /\ leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
           /\ s1_ok rho_ s1 4).
  + wp; ecall (sample_polynomials_4xH rho_ 0 4 _) => //.
    skip => &hr [_ [_ [_ [_ [_ [_ [-> h]]]]]]]; split => // _ r [hl hall].
    split => //; split; 1: by rewrite hl (lanes_mapE rho_ 0 4).
    have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
    move=> h3 h2 h1 h0.
    apply (s1_ok_write _ _ _ _ 3) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 2) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 1) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 0) => //; 1: smt().
    exact s1_ok0.
  wp; ecall (sample_polynomials_4xH rho_ 4 4 _) => //.
  skip => &hr [-> [hl h]]; split => // _ r [hl' hall].
  split; 1: by rewrite hl hl' (lanes_mapE rho_ 4 4).
  split => //.
  have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
  move=> h3 h2 h1 h0.
  apply (s2_ok_write _ _ _ _ 3) => //; 1: smt(); 2: by rewrite hl4.
  apply (s2_ok_write _ _ _ _ 2) => //; 1: smt(); 2: by rewrite hl4.
  apply (s2_ok_write _ _ _ _ 1) => //; 1: smt(); 2: by rewrite hl4.
  apply (s2_ok_write _ _ _ _ 0) => //; 1: smt(); 2: by rewrite hl4.
  exact s2_ok0.
rcondf 1; 1: by auto.
case @[ambient] (lvec = 5) => hl5.
- have hk6 : kvec = 6 by smt().
  rcondt 1; 1: by auto.
  seq 17 : (leak = (lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
                ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4)))
                ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 8 3))
            /\ s1_ok rho_ s1 5 /\ s2_ok rho_ s2 6); last first.
  + rcondf 1; 1: by auto => /#.
    by skip => &hr; rewrite hl5 hk6 /= ev_leak11 => -[-> ->].
  seq 6 : (rho_prime = rho_
           /\ leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
           /\ s1_ok rho_ s1 4).
  + wp; ecall (sample_polynomials_4xH rho_ 0 4 _) => //.
    skip => &hr [_ [_ [_ [_ [_ [_ [-> h]]]]]]]; split => // _ r [hl hall].
    split => //; split; 1: by rewrite hl (lanes_mapE rho_ 0 4).
    have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
    move=> h3 h2 h1 h0.
    apply (s1_ok_write _ _ _ _ 3) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 2) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 1) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 0) => //; 1: smt().
    exact s1_ok0.
  seq 6 : (rho_prime = rho_
           /\ leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
                ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4))
           /\ s1_ok rho_ s1 5 /\ s2_ok rho_ s2 3).
  + wp; ecall (sample_polynomials_4xH rho_ 4 4 _) => //.
    skip => &hr [-> [hl h]]; split => // _ r [hl' hall].
    split => //; split; 1: by rewrite hl hl' (lanes_mapE rho_ 4 4).
    have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
    move=> h3 h2 h1 h0.
    split; 1: by apply (s1_ok_write _ _ _ _ 4) => //; smt().
    apply (s2_ok_write _ _ _ _ 2) => //; 1: smt(); 2: by rewrite hl5.
    apply (s2_ok_write _ _ _ _ 1) => //; 1: smt(); 2: by rewrite hl5.
    apply (s2_ok_write _ _ _ _ 0) => //; 1: smt(); 2: by rewrite hl5.
    exact s2_ok0.
  wp; ecall (sample_polynomials_4xH rho_ 8 3 _) => //.
  skip => &hr [-> [hl [h1s h2s]]]; split => // _ r [hl' hall].
  have := hall 0 _; have := hall 1 _; have := hall 2 _ => //=.
  move=> h2 h1 h0.
  split; 1: by rewrite hl hl' (lanes_mapE rho_ 8 3).
  split => //.
  apply (s2_ok_write _ _ _ _ 5) => //; 1: smt(); 2: by rewrite hl5.
  apply (s2_ok_write _ _ _ _ 4) => //; 1: smt(); 2: by rewrite hl5.
  apply (s2_ok_write _ _ _ _ 3) => //; 1: smt().
  by rewrite hl5.
rcondf 1; 1: by auto.
have hl7 : lvec = 7 by smt().
have hk8 : kvec = 8 by smt().
rcondt 1; 1: by auto.
conseq (: _ ==>
     leak = ((lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4)))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 8 4)))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 12 3))
  /\ s1_ok rho_ s1 7 /\ s2_ok rho_ s2 8).
- by move=> &hr _ l s1 s2; rewrite hl7 hk8 /= ev_leak15 => -[-> ->].
seq 6 : (rho_prime = rho_
         /\ leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
         /\ s1_ok rho_ s1 4).
+ wp; ecall (sample_polynomials_4xH rho_ 0 4 _) => //.
  skip => &hr [_ [_ [_ [_ [_ [_ [-> h]]]]]]]; split => // _ r [hl hall].
  split => //; split; 1: by rewrite hl (lanes_mapE rho_ 0 4).
  have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
  move=> h3 h2 h1 h0.
  apply (s1_ok_write _ _ _ _ 3) => //; 1: smt().
  apply (s1_ok_write _ _ _ _ 2) => //; 1: smt().
  apply (s1_ok_write _ _ _ _ 1) => //; 1: smt().
  apply (s1_ok_write _ _ _ _ 0) => //; 1: smt().
  exact s1_ok0.
seq 6 : (rho_prime = rho_
         /\ leak = lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4))
         /\ s1_ok rho_ s1 7 /\ s2_ok rho_ s2 1).
+ wp; ecall (sample_polynomials_4xH rho_ 4 4 _) => //.
  skip => &hr [-> [hl h]]; split => // _ r [hl' hall].
  split => //; split; 1: by rewrite hl hl' (lanes_mapE rho_ 4 4).
  have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
  move=> h3 h2 h1 h0.
  split.
  - apply (s1_ok_write _ _ _ _ 6) => //; 1: smt().
    apply (s1_ok_write _ _ _ _ 5) => //; 1: smt().
    by apply (s1_ok_write _ _ _ _ 4) => //; smt().
  apply (s2_ok_write _ _ _ _ 0) => //; 1: smt(); 2: by rewrite hl7.
  exact s2_ok0.
seq 6 : (rho_prime = rho_
         /\ leak = (lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 0 4))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 4 4)))
              ++ lanes_leak (map (fun r => lpat (to_list rho_ ++ W2u8.to_list (W16.of_int r))) (iota_ 8 4))
         /\ s1_ok rho_ s1 7 /\ s2_ok rho_ s2 5).
+ wp; ecall (sample_polynomials_4xH rho_ 8 4 _) => //.
  skip => &hr [-> [hl [h1s h2s]]]; split => // _ r [hl' hall].
  have := hall 0 _; have := hall 1 _; have := hall 2 _; have := hall 3 _ => //=.
  move=> h3 h2 h1 h0.
  split; 1: by rewrite hl hl' (lanes_mapE rho_ 8 4).
  split => //.
  apply (s2_ok_write _ _ _ _ 4) => //; 1: smt(); 2: by rewrite hl7.
  apply (s2_ok_write _ _ _ _ 3) => //; 1: smt(); 2: by rewrite hl7.
  apply (s2_ok_write _ _ _ _ 2) => //; 1: smt(); 2: by rewrite hl7.
  apply (s2_ok_write _ _ _ _ 1) => //; 1: smt().
  by rewrite hl7.
wp; ecall (sample_polynomials_4xH rho_ 12 3 _) => //.
skip => &hr [-> [hl [h1s h2s]]]; split => // _ r [hl' hall].
have := hall 0 _; have := hall 1 _; have := hall 2 _ => //=.
move=> h2 h1 h0.
split; 1: by rewrite hl hl' (lanes_mapE rho_ 12 3).
split => //.
apply (s2_ok_write _ _ _ _ 7) => //; 1: smt(); 2: by rewrite hl7.
apply (s2_ok_write _ _ _ _ 6) => //; 1: smt(); 2: by rewrite hl7.
apply (s2_ok_write _ _ _ _ 5) => //; 1: smt().
by rewrite hl7.
qed.

hint solve 0 lossless : error_4x____sample_polynomials_ll.

lemma sample____error_vectors_ll : islossless M.sample____error_vectors.
proof. by islossless. qed.

(* -------------------------------------------------------------------- *)
(* The sampler is the specification's ExpandS, with its trace           *)
lemma error_vectors_correctH _rho :
  hoare [ M.sample____error_vectors : arg = _rho ==>
       res.`1 = ev_leak (map (fun r => lpat (to_list _rho ++ W2u8.to_list (W16.of_int r)))
                             (iota_ 0 (lvec + kvec)))
    /\ lifts_wpolylvec (lvec_unflatten256 res.`2)
         = (expandS (Bytes64.of_list (Array64.to_list _rho))).`1
    /\ wpolylvec_srng (lvec_unflatten256 res.`2) Eta Eta
    /\ lifts_wpolykvec (kvec_unflatten256 res.`3)
         = (expandS (Bytes64.of_list (Array64.to_list _rho))).`2
    /\ wpolykvec_srng (kvec_unflatten256 res.`3) Eta Eta ].
proof.
conseq (sample____error_vectorsP _rho) => // &hr _ r [-> [h1 h2]] /=.
have hrho : Bytes64.to_list (Bytes64.of_list (to_list _rho)) = to_list _rho.
- by rewrite Bytes64.of_listK // Array64.size_to_list.
have hp := param_sets.
do! split.
- apply LArray.tP => i rgi; rewrite /lifts_wpolylvec LArray.mapiE //=.
  have [-> _] := h1 i rgi.
  by rewrite /expandS /= LArray.initiE //= hrho IntegerToBytes2E 1:/#.
- by rewrite /wpolylvec_srng LArray.allP => i rgi; have [_ ->] := h1 i rgi.
- apply KArray.tP => i rgi; rewrite /lifts_wpolykvec KArray.mapiE //=.
  have [-> _] := h2 i rgi.
  by rewrite /expandS /= KArray.initiE //= hrho IntegerToBytes2E 1:/# addzC.
by rewrite /wpolykvec_srng KArray.allP => i rgi; have [_ ->] := h2 i rgi.
qed.

lemma error_vectors_correct _rho :
  phoare [ M.sample____error_vectors : arg = _rho ==>
       res.`1 = ev_leak (map (fun r => lpat (to_list _rho ++ W2u8.to_list (W16.of_int r)))
                             (iota_ 0 (lvec + kvec)))
    /\ lifts_wpolylvec (lvec_unflatten256 res.`2)
         = (expandS (Bytes64.of_list (Array64.to_list _rho))).`1
    /\ wpolylvec_srng (lvec_unflatten256 res.`2) Eta Eta
    /\ lifts_wpolykvec (kvec_unflatten256 res.`3)
         = (expandS (Bytes64.of_list (Array64.to_list _rho))).`2
    /\ wpolykvec_srng (kvec_unflatten256 res.`3) Eta Eta ] = 1%r.
proof. by conseq sample____error_vectors_ll (error_vectors_correctH _rho). qed.

end ErrorVectorsT.
