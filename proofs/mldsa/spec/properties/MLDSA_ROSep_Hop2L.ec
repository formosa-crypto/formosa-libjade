require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop1L.
require import Leakage.

(* Hop 2 with the leakage of key generation given to the adversary *)

abstract theory MLDSA_ROSep_Hop2L.

clone include MLDSA_ROSep_Hop1L.MLDSA_ROSep_Hop1L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

equiv rbpL_unset : RejBoundedPolyL(XOFS_O(DS2.RO1.RO)).sample ~ RejBoundedPolyL(XOFS_O(RoutedH)).sample :
  ={arg, glob XOFS_O} /\ !RoutedH.trset{2} /\
  inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2}
          RO_rest.RO.m{2} RO_pad.RO.m{2}
  ==> ={res, glob XOFS_O} /\ !RoutedH.trset{2} /\
      inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2}
              RO_rest.RO.m{2} RO_pad.RO.m{2}.
proof.
proc; while (={j, a, bs, glob XOFS_O} /\ !RoutedH.trset{2} /\
             inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}
                     DS5.RO2.RO.m{2} RO_rest.RO.m{2} RO_pad.RO.m{2});
  [by wp; call next_unset; auto | by inline *; auto].
qed.

equiv expandSL_unset : ExpandSL(XOFS_O(DS2.RO1.RO)).sample ~ ExpandSL(XOFS_O(RoutedH)).sample :
  ={arg, glob XOFS_O} /\ !RoutedH.trset{2} /\
  inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2}
          RO_rest.RO.m{2} RO_pad.RO.m{2}
  ==> ={res, glob XOFS_O} /\ !RoutedH.trset{2} /\
      inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2}
              RO_rest.RO.m{2} RO_pad.RO.m{2}.
proof.
proc; while (={r, rho, s1, s2, sl, glob XOFS_O} /\ !RoutedH.trset{2} /\
             inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}
                     DS5.RO2.RO.m{2} RO_rest.RO.m{2} RO_pad.RO.m{2});
  1: by wp; call rbpL_unset; auto.
by wp; while (={r, rho, s1, s2, sl, glob XOFS_O} /\ !RoutedH.trset{2} /\
              inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}
                      DS5.RO2.RO.m{2} RO_rest.RO.m{2} RO_pad.RO.m{2});
   [wp; call rbpL_unset; auto | auto].
qed.

equiv keygen_eqL : MLDSA_RO_DSL(DS2.RO1.RO, DS2.RO2.RO).keygen ~ MLDSA_RO_DSL(RoutedH, DS2.RO2.RO).keygen :
  ={glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} /\ !RoutedH.trset{2} /\
  inv_pre DS2.RO1.RO.m{1} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2}
          RO_rest.RO.m{2} RO_pad.RO.m{2}
  ==> ={res, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} /\ RoutedH.trset{2} /\
      (!RoutedH.bad{2} =>
       inv_view DS2.RO1.RO.m{1} RoutedH.trset{2} RoutedH.tr{2} DS5.RO3.RO.m{2} DS5.RO4.RO.m{2}
                DS5.RO5.RO.m{2} DS5.RO2.RO.m{2} RO_rest.RO.m{2} RO_pad.RO.m{2}).
proof.
proc; inline MLDSA_RO(DS2.RO1.RO, DS2.RO2.RO).keygen_derand_leak MLDSA_RO(RoutedH, DS2.RO2.RO).keygen_derand_leak.
wp; call (: true); 1: by sim.
wp; call squeeze_tr; call (: true); 1: by sim.
wp; call expandSL_unset; call (: ={glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
by wp; call squeeze_unset; wp; rnd; auto => />; smt(w1_bytes_big param_sets).
qed.

hoare rbpL_pre (rho0 : Bytes64.t) : RejBoundedPolyL(XOFS_O(RoutedH)).sample :
  !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ pre_ok rho0 RO_rest.RO.m /\
  take 64 (Bytes66.to_list rho) = Bytes64.to_list rho0
  ==> !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ pre_ok rho0 RO_rest.RO.m.
proof.
by proc; while (!RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\
                pre_ok rho0 RO_rest.RO.m /\
                take 64 (Bytes66.to_list XOFS_O.seed) = Bytes64.to_list rho0);
   [wp; call (next_pre rho0); auto | inline *; auto].
qed.

hoare expandSL_pre (rho0 : Bytes64.t) : ExpandSL(XOFS_O(RoutedH)).sample :
  !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ pre_ok rho0 RO_rest.RO.m /\
  rho = rho0
  ==> !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ pre_ok rho0 RO_rest.RO.m.
proof.
have hitb : forall r, size (IntegerToBytes r 2) = 2
  by move=> r; rewrite /IntegerToBytes /BitsToBytes /IntegerToBits size_take // size_map
       BitEncoding.BitChunking.size_chunk // BitEncoding.BS2Int.size_int2bs.
have hpre : forall r, take 64 (Bytes66.to_list
                        (Bytes66.of_list (Bytes64.to_list rho0 ++ IntegerToBytes r 2))) =
                      Bytes64.to_list rho0
  by move=> r; rewrite Bytes66.of_listK;
     [by rewrite size_cat Bytes64.size_to_list hitb | by rewrite take_size_cat].
proc; while (!RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\
             pre_ok rho0 RO_rest.RO.m /\ rho = rho0).
+ wp; call (rbpL_pre rho0); auto => />.
  by move=> &hr *; apply hpre.
by wp; while (!RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\
              pre_ok rho0 RO_rest.RO.m /\ rho = rho0);
   [wp; call (rbpL_pre rho0); auto => /> &hr *; apply hpre | auto].
qed.

phoare keygen_badL : [MLDSA_RO_DSL(RoutedH, DS2.RO2.RO).keygen :
  !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ RO_rest.RO.m = empty
  ==> RoutedH.bad] <= (2%r * p512).
proof.
proc; inline MLDSA_RO(RoutedH, DS2.RO2.RO).keygen_derand_leak.
seq 13 : (!RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ pre_ok rhop RO_rest.RO.m)
  1%r (2%r * p512) 0%r 1%r.
+ by conseq />.
+ by conseq (: _ ==> true) => //.
+ seq 1 : (RoutedH.bad) (2%r * p512) 1%r 1%r 0%r.
  + by conseq />.
  + exlim rhop => r0; call (squeeze_flip r0); auto => /> *.
    by have /= := key_sizes; smt().
  + by conseq (: _ ==> true) => //.
  + by hoare; wp; call (: true); auto.
  by [].
+ hoare; call (: true); 1: by conseq />.
  wp; ecall (expandSL_pre rhop); call (: true); 1: by conseq />.
  wp; call squeeze_short; wp; rnd; auto => />.
  by move=> &hr _ _ e _; have /= H := param_sets; smt(mem_empty).
by [].
qed.

hoare keygen_trsetL : MLDSA_RO_DSL(RoutedH, DS2.RO2.RO).keygen : true ==> RoutedH.trset.
proof.
proc; inline MLDSA_RO(RoutedH, DS2.RO2.RO).keygen_derand_leak; wp; call (: true); 1: by conseq />.
wp; call squeeze_trset; call (: true); 1: by conseq />.
by conseq (: _ ==> true) => //= *; have /= := key_sizes; smt().
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -RO_rest.RO, -RO_pad.RO }.

lemma hop2L_uptobad &m :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res \/ RoutedH.bad].
proof.
move=> A_ll.
have hS1 := sign_ll DS2.RO1.RO RO1_get_ll sib_RO1_ll.
have hS2 := sign_ll RoutedH RoutedH_get_ll sib_RoutedH_ll.
have hV1 := verify_ll DS2.RO1.RO RO1_get_ll sib_RO1_ll.
have hV2 := verify_ll RoutedH RoutedH_get_ll sib_RoutedH_ll.
byequiv (: ={glob A, glob XOFA_O, glob XOFS_O, glob MLDSA_RO_DS1} ==>
           !RoutedH.bad{2} => ={res}) => //; 2: smt().
proc.
seq 4 4 : (={glob A, glob XOFA_O, glob XOFS_O, glob DS2.RO2.RO, pk, DS2L.EUF_CMA.sk,
             DS2L.EUF_CMA.qs, MLDSA_RO_DS1.pkv} /\ RoutedH.trset{2} /\
           (!RoutedH.bad{2} =>
            inv_view DS2.RO1.RO.m{1} RoutedH.trset{2} RoutedH.tr{2} DS5.RO3.RO.m{2}
                     DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2} RO_rest.RO.m{2}
                     RO_pad.RO.m{2})).
+ inline MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).keygen MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).keygen.
  wp; call keygen_eqL; inline *; auto => />.
  by move=> y; rewrite mem_empty.
seq 1 1 : (={pk} /\ RoutedH.trset{2} /\
           (!RoutedH.bad{2} =>
            ={m, s, glob XOFA_O, glob DS2.RO2.RO, DS2L.EUF_CMA.qs} /\
            inv_view DS2.RO1.RO.m{1} RoutedH.trset{2} RoutedH.tr{2} DS5.RO3.RO.m{2}
                     DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2} RO_rest.RO.m{2}
                     RO_pad.RO.m{2})).
+ call (: RoutedH.bad,
          ={glob XOFA_O, glob XOFS_O, glob DS2.RO2.RO, DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs,
            MLDSA_RO_DS1.pkv} /\ RoutedH.trset{2} /\
          inv_view DS2.RO1.RO.m{1} RoutedH.trset{2} RoutedH.tr{2} DS5.RO3.RO.m{2}
                   DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} DS5.RO2.RO.m{2} RO_rest.RO.m{2}
                   RO_pad.RO.m{2},
          RoutedH.trset{2}).
  + by move=> H1 H2 O hO h2 h1; apply (A_ll H1 H2 O).
  + by proc; inline MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).sign
                    MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).sign;
       wp; call sign_set; auto => />.
  + move=> &2 _; conseq (: true ==> true) => //; proc.
    by inline MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).sign; wp; call hS1; auto => />;
       exact drnd_ll.
  + move=> _; proc; inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).sign; wp.
    call (: RoutedH.bad /\ RoutedH.trset ==> RoutedH.bad /\ RoutedH.trset).
    + by conseq hS2 (sign_keep true) => /#.
    auto => />.
    by move=> &hr _ _; exact drnd_ll.
  + by proc; auto => />.
  + by move=> &2 _; conseq (: true ==> true) => //; islossless; exact W8.dword_ll.
  + by move=> _; proc; auto => /> *; exact W8.dword_ll.
  + by proc*; call get_set; auto => />.
  + by move=> &2 _; conseq RO1_get_ll.
  + by move=> _; conseq RoutedH_get_ll (get_keep true) => /#.
  by auto => /> /#.
inline{1} MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).verify.
inline{2} MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).verify; wp.
case (RoutedH.bad{2}); last by call verify_set; auto => /> /#.
call{1} (: true ==> true); 1: by proc; wp; call Squeeze_RO1_ll; wp; call hV1; auto.
call{2} (: RoutedH.bad /\ RoutedH.trset ==> RoutedH.bad /\ RoutedH.trset).
+ by conseq (: true ==> true) (verify_keep true) => //;
     [smt() | proc; wp; call (Squeeze_ll RoutedH RoutedH_get_ll); wp; call hV2; auto].
by auto => />.
qed.

local lemma hop2L_bad &m :
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : RoutedH.bad] <=
  2%r * p512.
proof.
byphoare => //; proc; seq 4 : RoutedH.bad (2%r * p512) 1%r 1%r 0%r RoutedH.trset.
+ by inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).keygen; wp; call keygen_trsetL; inline *; auto.
+ by inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).keygen; wp; call keygen_badL; inline *; auto.
+ by conseq (: _ ==> true) => //.
+ hoare; inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).verify; wp.
  call (verify_keep false); wp; call (: RoutedH.trset /\ !RoutedH.bad);
    last by auto => /#.
  + by proc; inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).sign; wp; call (sign_keep false);
       auto => /#.
  + by proc; auto.
  + by conseq (get_keep false) => /#.
by [].
qed.

(* Hop 2: SHAKE256 is answered by the routed oracle *)
lemma hop2L &m :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] + 2%r * p512.
proof.
move=> A_ll; have := hop2L_uptobad &m A_ll.
by rewrite Pr[mu_or]; have := hop2L_bad &m; smt(mu_bounded).
qed.

end section.

end MLDSA_ROSep_Hop2L.
