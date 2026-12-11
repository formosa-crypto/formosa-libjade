require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop4L.
require import Leakage.

(* Hop 5.1 with the leakage of key generation given to the adversary *)

abstract theory MLDSA_ROSep_Hop5L.

clone include MLDSA_ROSep_Hop4L.MLDSA_ROSep_Hop4L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

equiv rbpL5 (rp : Bytes64.t) : RejBoundedPolyL(XOFS_O(RO_S.RO)).sample ~ RejBoundedPolyL(XOFS_O(RO_S.RO)).sample :
  seedS rp rho{1} rho{2} /\ renS rp RO_S.RO.m{1} RO_S.RO.m{2}
  ==> ={res} /\ renS rp RO_S.RO.m{1} RO_S.RO.m{2}.
proof.
by proc; while (={j, a, bs, XOFS_O.pos} /\ seedS rp XOFS_O.seed{1} XOFS_O.seed{2} /\
                renS rp RO_S.RO.m{1} RO_S.RO.m{2});
   [wp; call (next5 rp); auto => /> | inline *; auto => />].
qed.

equiv expandSL5 (rp : Bytes64.t) : ExpandSL(XOFS_O(RO_S.RO)).sample ~ ExpandSL(XOFS_O(RO_S.RO)).sample :
  rho{1} = rp /\ rho{2} = cS /\ renS rp RO_S.RO.m{1} RO_S.RO.m{2}
  ==> ={res} /\ renS rp RO_S.RO.m{1} RO_S.RO.m{2}.
proof.
by proc; do 2! (while (={r, s1, s2, sl} /\ rho{1} = rp /\ rho{2} = cS /\ renS rp RO_S.RO.m{1} RO_S.RO.m{2});
                [by wp; call (rbpL5 rp); auto => />; smt(seedS_of) | wp]); auto => />.
qed.

equiv keygen5L : MLDSA_RO_DS3L(RoutedH, DS2.RO2.RO).keygen ~ MLDSA_RO_DS4L(RoutedH, DS2.RO2.RO).keygen :
  ={glob DS2.RO2.RO, glob XOFA_O, glob RoutedH}
  ==> res{2}.`1 = res{1}.`1 /\ res{2}.`2 = setK res{1}.`2 cK /\
      take 32 (drop 32 (BytesSK.to_list res{1}.`2)) = drop 32 St5.r1{2} /\
      ={glob DS2.RO2.RO, glob XOFA_O, glob RoutedH, RO_v.RO.m} /\
      inv5 St5.epsp{2} St5.r1{2} RO_seed.RO.m{1} RO_S.RO.m{1} RO_rhopp.RO.m{1} RO_rhopp.RO.m{2}.
proof.
proc; inline{1} RO_seed.RO.init RO_S.RO.init RO_rhopp.RO.init RO_v.RO.init;
  inline{2} RO_S.RO.init RO_rhopp.RO.init RO_v.RO.init.
seq 8 9 : (={glob DS2.RO2.RO, glob XOFA_O, glob RoutedH, RO_v.RO.m, rho} /\
           RO_S.RO.m{1} = empty /\ RO_S.RO.m{2} = empty /\
           RO_rhopp.RO.m{1} = empty /\ RO_rhopp.RO.m{2} = empty /\
           (forall x, x \in RO_seed.RO.m{1} => x.`1 = Bytes34.to_list St5.epsp{2}) /\
           drop 32 (Bytes64.to_list rhop{1}) = take 32 St5.r1{2} /\
           Bytes32.to_list _K{1} = drop 32 St5.r1{2}).
+ inline{1} Squeeze(RO_seed.RO).squeeze.
  unroll{1} 11; rcondt{1} 11; 1: by auto.
  unroll{1} 14; rcondt{1} 14; 1: by move=> &m; wp; call (: true); auto.
  rcondf{1} 17; 1: by move=> &m; inline *; auto.
  inline{1} RO_seed.RO.get; wp; rnd; wp; rnd; wp; rnd; auto => />.
  move=> e _ r0 hr0; rewrite mem_empty /= => r1 hr1; rewrite mem_set mem_empty /= !get_setE /=.
  have hs0 : size r0 = 64 by move: hr0; rewrite /dblock supp_dlist //; smt().
  have hs1 : size r1 = 64 by move: hr1; rewrite /dblock supp_dlist //; smt().
  have -> : take 128 (r0 ++ r1) = r0 ++ r1 by rewrite take_oversize // size_cat /#.
  rewrite take_cat drop_cat drop_cat hs0 /=; split; 1: by move=> x2; rewrite !mem_set mem_empty /= => -[] ->.
  rewrite take_cat size_drop // hs0 /= Bytes64.of_listK.
  + by rewrite size_cat size_drop // size_take // /#.
  by rewrite drop_size_cat 1:size_drop // 1:/# Bytes32.of_listK // size_drop // /#.
exlim rhop{1}, _K{1} => rp k0; wp; call (skEncode_setK k0); wp; call (: ={glob RoutedH}); 1: by sim.
call (: true); 1: by sim.
wp; call (expandSL5 rp); call (: ={glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
auto => /> &1 &2 hseed hrp hk; split; 1: by rewrite /renS; smt(emptyE mem_empty).
move=> _ _ mL mR h1 _ sk1 hsk; rewrite hsk hk /=; split; 2: by smt(emptyE mem_empty).
move=> x; rewrite domE h1; case: (size x.`1 = 66 /\ take 64 x.`1 = Bytes64.to_list rp) => // -[hs hp] _.
by rewrite hs hp hrp.
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -RO_rest.RO, -RO_pad.RO,
  -RO_seed.RO, -RO_S.RO, -RO_rhopp.RO, -RO_v.RO, -CountH, -CountS, -St5 }.

(* Hop 5.1, exact: the seed blocks are direct samples, ExpandS and K are constants in the scheme *)
lemma hop5_1L &m :
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS3L, A).main() @ &m :
       res \/ bad4 RoutedH.tr RO_rest.RO.m RO_seed.RO.m RO_S.RO.m RO_rhopp.RO.m] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS4L, A).main() @ &m :
       res \/ bad5 RoutedH.tr RO_rest.RO.m St5.epsp St5.r1 RO_rhopp.RO.m].
proof.
byequiv (: ={glob A, glob XOFA_O} ==>
           res{1} \/ bad4 RoutedH.tr{1} RO_rest.RO.m{1} RO_seed.RO.m{1} RO_S.RO.m{1} RO_rhopp.RO.m{1} =>
           res{2} \/ bad5 RoutedH.tr{2} RO_rest.RO.m{2} St5.epsp{2} St5.r1{2} RO_rhopp.RO.m{2}) => //.
proc; call (: ={pk, m, sigma, glob DS2.RO2.RO, glob XOFA_O, glob RoutedH} ==> ={res, glob RoutedH});
  1: by sim.
call (: ={glob DS2.RO2.RO, glob XOFA_O, glob RoutedH, RO_v.RO.m, DS2L.EUF_CMA.qs} /\
        DS2L.EUF_CMA.sk{2} = setK DS2L.EUF_CMA.sk{1} cK /\
        take 32 (drop 32 (BytesSK.to_list DS2L.EUF_CMA.sk{1})) = drop 32 St5.r1{2} /\
        inv5 St5.epsp{2} St5.r1{2} RO_seed.RO.m{1} RO_S.RO.m{1} RO_rhopp.RO.m{1} RO_rhopp.RO.m{2}).
+ by proc; exlim St5.r1{2} => r1; call (sign5 (drop 32 r1)); auto => />.
+ by proc; auto.
+ by proc*; call (: ={glob RoutedH}); [by sim | auto].
call keygen5L; inline *; auto => />.
move=> rL rR mS mpp1 ms ep r1 mpp2 h _ _ _ _ _ _; split; 1: by rewrite h.
move=> _ ro mpp1' tr qs mrest mpp2' hs hS h1 h2 b.
have hb := bad4_bad5 tr mrest ms mS mpp1' mpp2' ep r1 _; 1: by rewrite /inv5 /renK; do !split => //.
smt().
qed.

end section.

end MLDSA_ROSep_Hop5L.
