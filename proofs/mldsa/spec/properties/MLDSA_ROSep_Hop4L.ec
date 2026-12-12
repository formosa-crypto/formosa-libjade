require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop3L.
require import Leakage.

(* Hop 4 with the leakage of key generation given to the adversary *)

abstract theory MLDSA_ROSep_Hop4L.

clone include MLDSA_ROSep_Hop3L.MLDSA_ROSep_Hop3L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

lemma RejBoundedPolyL_e (H <: BlockOracle) (v : xreal) :
  (forall v, ehoare [H.get : v ==> v]) => ehoare [RejBoundedPolyL(XOFS_O(H)).sample : v ==> v].
proof.
move=> hH; proc; while (v); [by move=> &hr; apply xle_cxr_r | | by inline *; auto].
seq 1 : v; 2: by auto.
by call (XOFS_next_e H v hH); skip => &hr; apply xle_cxr_r.
qed.

lemma ExpandSL_e (H <: BlockOracle) (v : xreal) :
  (forall v, ehoare [H.get : v ==> v]) => ehoare [ExpandSL(XOFS_O(H)).sample : v ==> v].
proof.
move=> hH; proc; while (v).
+ by move=> &hr; apply xle_cxr_r.
+ by wp; call (RejBoundedPolyL_e H v hH); auto => &hr; apply xle_cxr_r.
wp; while (v); [by move=> &hr; apply xle_cxr_r | | by auto].
by wp; call (RejBoundedPolyL_e H v hH); auto => &hr; apply xle_cxr_r.
qed.

equiv rbpL4 : RejBoundedPolyL(XOFS_O(RoutedH)).sample ~ RejBoundedPolyL(XOFS_O(RO_S.RO)).sample :
  ={rho, glob XOFS_O} /\
  ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
  !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\ RO_v.RO.m{2} = empty /\
  hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
  inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2}
  ==> ={res, glob XOFS_O} /\
      ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
      !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\ RO_v.RO.m{2} = empty /\
      hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
      inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2}.
proof.
by proc; while (={j, a, bs, glob XOFS_O} /\
                ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
                  DS5.RO5.RO.m} /\
                !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\
                RO_v.RO.m{2} = empty /\
                hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
                inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}
                  RO_v.RO.m{2});
   [wp; call next4; auto => /> | inline *; auto => />].
qed.

equiv expandSL4 : ExpandSL(XOFS_O(RoutedH)).sample ~ ExpandSL(XOFS_O(RO_S.RO)).sample :
  ={rho, glob XOFS_O} /\
  ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
  !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\ RO_v.RO.m{2} = empty /\
  hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
  inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2}
  ==> ={res, glob XOFS_O} /\
      ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
      !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\ RO_v.RO.m{2} = empty /\
      hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
      inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2}.
proof.
proc; while (={r, s1, s2, sl, rho, glob XOFS_O} /\
             ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
               DS5.RO5.RO.m} /\
             !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\
             RO_v.RO.m{2} = empty /\
             hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
             inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}
               RO_v.RO.m{2}).
+ by wp; call rbpL4; auto => />.
by wp; while (={r, s1, s2, sl, rho, glob XOFS_O} /\
              ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
                DS5.RO5.RO.m} /\
              !RoutedH.trset{2} /\ RO_rest.RO.m{2} = empty /\ RO_rhopp.RO.m{2} = empty /\
              RO_v.RO.m{2} = empty /\
              hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
              inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}
                RO_v.RO.m{2});
   [wp; call rbpL4; auto => /> | auto => />].
qed.

equiv keygen4L : MLDSA_RO_DS2L(RoutedH, DS2.RO2.RO).keygen ~ MLDSA_RO_DS3L(RoutedH, DS2.RO2.RO).keygen :
  ={glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} /\
  ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
  !RoutedH.trset{2} /\ RO_rest.RO.m{1} = empty /\ RO_rest.RO.m{2} = empty
  ==> ={res, glob DS2.RO2.RO, glob XOFA_O} /\
      ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m, DS5.RO5.RO.m} /\
      RoutedH.trset{2} /\ hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
      !bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} /\
      inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2}.
proof.
proc; inline{1} MLDSA_RO(RoutedH, DS2.RO2.RO).keygen_derand_leak.
inline{2} RO_seed.RO.init RO_S.RO.init RO_rhopp.RO.init RO_v.RO.init.
wp; call (: true); 1: by sim.
wp; call pktr4; call (: true); 1: by sim.
wp; call expandSL4; call (: ={glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
wp; call squeezeseed4; wp; rnd; auto => /> &2 _ e _; split; 1: smt(mem_empty).
by move=> *; rewrite /bad4; have /= := key_sizes; smt(mem_empty).
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -RO_rest.RO, -RO_pad.RO,
  -RO_seed.RO, -RO_S.RO, -RO_rhopp.RO, -RO_v.RO, -CountH, -CountS }.

lemma hop4L_uptobad &m :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
       res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
       res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m \/
       bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m].
proof.
move=> A_ll.
byequiv (: ={glob A, glob XOFA_O, glob XOFS_O} ==>
           res{1} \/ mapbad RoutedH.tr{1} DS5.RO4.RO.m{1} DS5.RO5.RO.m{1} =>
           res{2} \/ mapbad RoutedH.tr{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} \/
           bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}) => //.
proc; seq 4 4 : (={glob A, glob DS2.RO2.RO, glob XOFA_O, pk, DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs} /\
                 ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
                   DS5.RO5.RO.m} /\
                 RoutedH.trset{2} /\ hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
                 !bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} /\
                 inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}
                   RO_v.RO.m{2}).
+ by call keygen4L; inline *; auto => />.
seq 1 1 : (={pk} /\ RoutedH.trset{2} /\
           (!bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} =>
            ={m, s, glob DS2.RO2.RO, glob XOFA_O, DS2L.EUF_CMA.qs} /\
            ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
              DS5.RO5.RO.m})).
+ call (: bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m,
          ={glob DS2.RO2.RO, glob XOFA_O, DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs} /\
          ={RoutedH.tr, RoutedH.trset, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m, DS5.RO4.RO.m,
            DS5.RO5.RO.m} /\
          RoutedH.trset{2} /\ hshape RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2} RO_v.RO.m{2} /\
          inv4 RO_rest.RO.m{1} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}
            RO_v.RO.m{2},
          RoutedH.trset{2}).
  - by move=> H1 H2 O hO h2 h1; apply (A_ll H1 H2 O).
  - by proc; call sign4; auto => />; smt().
  - by move=> &2 _; conseq (: true ==> true) => //; proc; call sign2_ll; auto.
  - by move=> _; proc;
       call (: bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m /\ RoutedH.trset
               ==> bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m /\ RoutedH.trset);
       [conseq sign3_ll sign3_B => /# | auto].
  - by proc; auto => /> /#.
  - by move=> &2 _; conseq (: true ==> true) => //; islossless; exact W8.dword_ll.
  - by move=> _; proc; auto => /> *; exact W8.dword_ll.
  - by proc*; call get4; auto => /> /#.
  - by move=> &2 _; conseq RoutedH_get_ll.
  - by move=> _; conseq RoutedH_get_ll get_B4 => /#.
  by skip => /> /#.
inline{1} MLDSA_RO_DS2L(RoutedH, DS2.RO2.RO).verify.
inline{2} MLDSA_RO_DS3L(RoutedH, DS2.RO2.RO).verify; wp.
case (bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2}).
+ conseq (: _ ==> bad4 RoutedH.tr{2} RO_rest.RO.m{2} RO_seed.RO.m{2} RO_S.RO.m{2} RO_rhopp.RO.m{2});
    1: smt().
  call{2} (: bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m
             ==> bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m);
    1: by conseq verify2_ll verify3_B.
  by call{1} verify2_ll; auto => />.
call (: ={pk, m, sigma, glob DS2.RO2.RO, glob XOFA_O, RO_pad.RO.m, DS5.RO2.RO.m, DS5.RO3.RO.m,
          DS5.RO4.RO.m, DS5.RO5.RO.m} ==> ={res, DS5.RO4.RO.m, DS5.RO5.RO.m}); 1: by sim.
by auto => /> /#.
qed.

local ehoare CountS_sign_mbL (qH qS : int) :
  CountS(DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).O).sign :
  potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m
  ==> potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m.
proof.
proc; inline DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).O.sign; wp.
exlim RoutedH.tr, CountH.c, CountS.c => t0 ch cs.
call /(fun y => (CountH.c = ch /\ CountS.c = cs + 1) `|`
                (if ch <= qH /\ cs + 1 <= qS then y else 0%xr))
     (sign3_mb t0 ((qH - ch)%r * p512 + (qS - (cs + 1))%r * ((1 + kappa_max)%r * p512) +
                   2%r * p512)).
+ move=> &hr; apply xle_cxr_r => [#] hch hcs; rewrite /potm hch hcs.
  case: (ch <= qH /\ cs + 1 <= qS) => hok //=.
  by apply xle_cxr => /> *; apply le_pos; smt(kappa_max_bnd).
auto => &hr /=; apply xle_cxr_r => [#] ->> ->> ->>; rewrite /potm.
case: (CountH.c{hr} <= qH /\ CountS.c{hr} + 1 <= qS) => hok /=; last by apply xle0x.
have -> /= : CountH.c{hr} <= qH /\ CountS.c{hr} <= qS by smt().
apply xle_cxr => /> hts; have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
by split; [smt(RealOrder.mulr_ge0 kappa_max_bnd) | apply le_pos; smt(kappa_max_bnd)].
qed.

local lemma mb_okL (qH qS : int) &m : 0 <= qH => 0 <= qS =>
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
     mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m /\ CountH.c <= qH /\ CountS.c <= qS] <=
  qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512.
proof.
move=> hqH hqS; byehoare => //; last first.
+ have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
  by smt(RealOrder.mulr_ge0 kappa_max_bnd).
have hll : is_lossless dxi by rewrite /dxi; apply dmap_ll; apply dlist_ll; apply W8.dword_ll.
proc; inline MLDSA_RO_DS3L(RoutedH, DS2.RO2.RO).keygen
             DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).A.forge.
seq 23 : ((RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|`
          (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
+ wp; call /(fun y => (RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|` y)
           (skEncode_e (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
  wp; call (pksq_mb (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
  call /(fun y => (!RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|` y)
       (pkEncode_e (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
  + by move=> &hr /=; have /= := key_sizes; smt().
  wp; call /(fun y => (!RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|` y)
           (ExpandSL_e RO_S.RO (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) +
                               2%r * p512)%xr RO_S_e).
  call /(fun y => (!RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|` y)
       (ExpandA_e (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
  wp; call /(fun y => (!RoutedH.trset /\ DS5.RO4.RO.m = empty /\ DS5.RO5.RO.m = empty) `|` y)
           (Squeeze_e RO_seed.RO (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) +
                                  2%r * p512)%xr RO_seed_e).
  by wp; inline *; auto => &hr; rewrite EpC hll smul1m.
seq 5 : (potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m).
+ wp; call (: potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m
              ==> potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m).
  + proc (potm qH qS CountH.c CountS.c RoutedH.trset RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m).
    + by move=> &hr.
    + by move=> &hr.
    + by apply (CountS_sign_mbL qH qS).
    + by apply (RO2_get_potm qH qS).
    by apply (CountH_get_mb qH qS).
  auto => &hr /=; apply xle_cxr_r => [#] hts h4 h5; rewrite /potm hqH hqS /= h4 h5.
  have -> : !mapbad RoutedH.tr{hr} empty empty by rewrite /mapbad; smt(emptyE).
  by rewrite hts cxr_true /b2r /=.
inline MLDSA_RO_DS3L(RoutedH, DS2.RO2.RO).verify; wp.
exlim RoutedH.tr, CountH.c, CountS.c => t0 ch cs.
call /(fun y => (CountH.c = ch /\ CountS.c = cs) `|` (if ch <= qH /\ cs <= qS then y else 0%xr))
     (verify3_mb t0).
+ by move=> &hr; apply xle_cxr_r => [#] -> ->; case: (ch <= qH /\ cs <= qS) => hok /=.
wp; skip => &hr /=; apply xle_cxr_r => [#] ->> ->> ->>; rewrite /potm.
case: (CountH.c{hr} <= qH /\ CountS.c{hr} <= qS) => hok //=.
apply xle_cxr => /> *; have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
have h1 : 0%r <= (qH - CountH.c{hr})%r * p512 by apply RealOrder.mulr_ge0; smt().
have h2 : 0%r <= (qS - CountS.c{hr})%r * ((1 + kappa_max)%r * p512)
  by apply RealOrder.mulr_ge0; [smt() | apply RealOrder.mulr_ge0; smt(kappa_max_bnd)].
by apply le_pos; smt().
qed.

local lemma count_ok4L (qH qS : int) &m :
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
     !(CountH.c <= qH /\ CountS.c <= qS)] = 0%r.
proof.
move=> A_count; byphoare => //; hoare; proc.
inline DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).A.forge.
call (: true); 1: by conseq />.
wp; call (A_count (<: RoutedH) (<: DS2.RO2.RO)
                  (<: DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).O)).
by wp; call (: true); [by conseq /> | inline *; auto].
qed.

local lemma mb_countL &m :
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
     mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] =
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
     mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m].
proof.
byequiv (_ : ={glob A, glob XOFA_O, glob XOFS_O} ==> ={RoutedH.tr, DS5.RO4.RO.m, DS5.RO5.RO.m}) => //.
proc; inline{2} DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).A.forge.
call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
wp; call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob RO_rhopp.RO, glob RO_v.RO,
              DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs}).
+ by proc; inline{2} 2; wp; sim.
+ by sim.
+ by proc*; inline{2} 1; wp; call (: ={glob RoutedH}); [by sim | auto].
by wp; call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} ==>
               ={res, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob RO_rhopp.RO, glob RO_v.RO});
   [proc; sim | inline *; auto].
qed.

(* mapbad is bounded in G3: the hidden queries no longer reach H_mu or H_ct, so each H_mu or
   H_ct output comes from an adversary query or a direct scheme query *)
lemma hop4L_mapbad (qH qS : int) &m : 0 <= qH => 0 <= qS =>
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
     mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] <=
  (qH + qS * (1 + kappa_max) + 2)%r * p512.
proof.
move=> hqH hqS A_count; rewrite (mb_countL &m).
have h4 := mb_okL qH qS &m hqH hqS.
have h5 := count_ok4L qH qS &m A_count.
have h3 : Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
             mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] <=
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
             mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m /\ CountH.c <= qH /\ CountS.c <= qS] +
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, CountAL(A)).main() @ &m :
             !(CountH.c <= qH /\ CountS.c <= qS)].
+ rewrite Pr[mu_split (CountH.c <= qH /\ CountS.c <= qS)]; apply RealOrder.ler_add2l.
  by rewrite Pr[mu_sub].
have -> : (qH + qS * (1 + kappa_max) + 2)%r * p512 =
          qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512.
+ by rewrite !fromintD fromintM; ring.
smt().
qed.

(* Hop 4: the hidden inputs leave the routed oracle; mapbad is bounded in G3.
   bad4 is carried, not bounded in G3: there rho', K and rho'' are still outputs of the hidden
   oracles. Once these are eliminated (hop 5) they are direct samples, independent of the
   adversary's view, and bad4 is bounded by a union bound over the adversary's queries. *)
lemma hop4L (qH qS : int) &m : 0 <= qH => 0 <= qS =>
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
       res \/ bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m] +
  2%r * p512 + (qH + qS * (1 + kappa_max) + 2)%r * p512.
proof.
move=> hqH hqS A_ll A_count.
have h3 := hop3L A &m A_ll.
have h4 := hop4L_uptobad &m A_ll.
have h5 := hop4L_mapbad qH qS &m hqH hqS A_count.
have h6 : Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
             res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m \/
             bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m] <=
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
             (res \/ bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m) \/
             mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m]
  by rewrite Pr[mu_sub] => /#.
have h7 : Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
             (res \/ bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m) \/
             mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] <=
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
             res \/ bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m] +
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
             mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m]
  by rewrite Pr[mu_or]; smt(mu_bounded).
smt().
qed.

end section.

end MLDSA_ROSep_Hop4L.
