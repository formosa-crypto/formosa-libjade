require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop5L.
require import Leakage.

abstract theory MLDSA_Security_L.

clone include MLDSA_ROSep_Hop5L.MLDSA_ROSep_Hop5L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.


(*************** The leakage of key generation, simulated ****************)

(* the seed rho is the prefix of the encoded public key *)
lemma pk_rho_enc (r : Bytes32.t) (t1 : polykvec) :
  pk_rho (BytesPK.of_list (Bytes32.to_list r ++
            flatten (map (fun p => SimpleBitPack p (2 ^ (q_bits - d) - 1)) (KArray.to_list t1)))) = r.
proof.
have /= H := param_sets.
have hb : RealExp.ilog 2 1023 + 1 = 10 by rewrite (_ : RealExp.ilog 2 1023 = 9) // RealExp.ilog_eq.
pose xs := map (fun (p : Rq.poly) => SimpleBitPack p 1023) (KArray.to_list t1).
have hxs : forall x, x \in xs => size x = 320 by move=> x /mapP [p [_ ->]]; rewrite size_SimpleBitPack // hb.
have hsz : size (Bytes32.to_list r ++ flatten xs) = 32 + 320 * kvec
  by rewrite size_cat Bytes32.size_to_list (size_flatten_ctt 320) // /xs size_map KArray.size_to_list.
rewrite /pk_rho -/xs BytesPK.of_listK; 1: by rewrite hsz; smt().
by rewrite take_cat Bytes32.size_to_list /= ?take0 ?cats0 Bytes32.to_listK.
qed.


(* ExpandS with its leakage over a fresh RO_S, against ExpandS and an
   independent pattern *)
module ESL3 = {
  proc sample(rho : Bytes64.t) : polylvec * polykvec * leakage = {
    var ss, sl, s1, s2;
    (ss, sl) <@ ExpandSL(XOFS_O(RO_S.RO)).sample(rho);
    (s1, s2) <- ss;
    return (s1, s2, sl);
  }
}.

module ESplit = {
  proc sample(rho : Bytes64.t) : polylvec * polykvec * leakage = {
    var s1, s2, lp;
    (s1, s2) <@ ExpandS(XOFS_O(RO_S.RO)).sample(rho);
    lp <$ dkpat;
    return (s1, s2, lp);
  }
}.

module ESS = {
  proc sample() : polylvec * polykvec * leakage = {
    var r;
    r <@ SS7L.sample();
    return (r.`1.`1, r.`1.`2, r.`2);
  }
}.

equiv ESL3_ESplit : ESL3.sample ~ ESplit.sample :
  ={rho} /\ RO_S.RO.m{1} = empty /\ RO_S.RO.m{2} = empty ==> ={res}.
proof.
transitivity ESS.sample (RO_S.RO.m{1} = empty ==> ={res}) (RO_S.RO.m{2} = empty ==> ={res}) => //.
- by proc; wp; call expandSL_fresh; auto.
proc; inline{1} SS7L.sample.
outline{1} [1 .. 2] by { (s1, s2) <@ SS7.sample(); }.
outline{2} [2 .. 2] by { lp <@ SampleKPat.sample(); }.
wp; call pats_dkpat.
call (: RO_S.RO.m{2} = empty ==> ={res}); 2: by auto.
by symmetry; conseq expandS_fresh => /#.
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2L.EUF_CMA,
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO1.RO, -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -DS5.EUF_CMA, -RO_rest.RO,
  -RO_pad.RO, -RO_pad.FRO, -RO_seed.RO, -RO_S.RO, -RO_rhopp.RO, -RO_v.RO, -CountH, -CountS, -St5,
  -RO_lp.RO, -RO_lp.FRO, -St6, -St7, -Router, -RO_y.RO, -DS8.EUF_CMA, -DS10.EUF_CMA, -DS10.RO5.RO,
  -RO_hr.RO, -Router10, -DS11.EUF_CMA, -RO_xc.RO, -RO_xc.FRO, -Router11, -DST.RO1.RO, -DST.RO2.RO,
  -DST.RO3.RO, -DST.RO4.RO, -DST.RO5.RO, -DST.EUF_CMA, -RO_xr.RO, -G13, -Coins, -CountG,
  (* the target and its security proof *)
  -MP.T.XA.RO, -MP.T.SIB.XOF.RO, -MP.T.ROtr.RO, -MP.T.ROmu.RO, -MP.T.ROct.RO,
  -MP.T.O_CMA, -MP.T.CountXA, -MP.T.CountXC, -MP.T.CountHtr, -MP.T.CountHmu,
  -MP.T.CountHct, -MP.T.CountS,
  -MP.EA.RS.RO, -MP.EA.RS.IS.RO, -MP.EA.RS.Sim, -MP.EA.RS.ISR,
  -MP.RA, -MP.O_CMA1, -MP.XASim, -MP.LX.RO, -MP.HctT, -MP.HmuB, -MP.RedSt,
  -MP.SD.FSaCR.DSS.DS.Stateless.O_CMA_Default, -MP.SD.H, -MP.SD.OpBasedSig,
  -MP.SD.O_CMA_Default_G, -MP.SD.RO_G, -MP.SD.OpBasedSigG,
  -MP.SD.CMAtoKOA.ORedKOA, -MP.SD.CMAtoKOA.CountS, -MP.SD.CMAtoKOA.CountH,
  -MP.SD.SIB.ORedXOFROC, -MP.SD.SIB.XOF.RO, -MP.SD.SIB.ROC.RO, -MP.SD.SIB.ROC.FRO, -MP.SD.XOF,
  -MP.SD.HctRO.RO, -MP.SD.HctRO.FRO, -MP.SD.CacheRO,
  -MP.SD.DSSXOF.DS.Stateless.O_CMA_Default,
  -MP.SD.CountS, -MP.SD.CountH, -MP.SD.CountX, -MP.SD.CountSX, -MP.SD.OConv,
  -MP.SD.G, -MP.SD.RqStMSIS.Std.PRO.RO, -MP.SD.RqStMSIS.ORed,
  -MP.SD.OpBased.P, -MP.SD.OpBased.V,
  -MP.SD.CG.FSaG.DSS.DS.Stateless.O_CMA_Default, -MP.SD.CG.FSaG.DSS.PRO.RO,
  -MP.SD.CG.FSaCR.DSS.DS.Stateless.O_CMA_Default, -MP.SD.CG.FSaCR.DSS.PRO.RO,
  -MP.SD.FSaG.DSS.DS.Stateless.O_CMA_Default, -MP.SD.FSaG.DSS.PRO.RO,
  -MP.SD.CMAtoKOA.FSaG.DSS.DS.Stateless.O_CMA_Default, -MP.SD.CMAtoKOA.FSaG.DSS.PRO.RO,
  -MP.SD.CMAtoKOA.OP.P, -MP.SD.CMAtoKOA.OP.V, -MP.SD.CMAtoKOA.RH.RO.RO,
  -MP.SD.CMAtoKOA.RH.Count, -MP.SD.CMAtoKOA.RH.OSign, -MP.SD.CMAtoKOA.OGame1,
  -MP.SD.CMAtoKOA.RedOnce
}.

declare axiom AL_ll
  (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}) :
  islossless H1.get => islossless H2.get => islossless O.sign =>
  islossless A(H1, H2, O).forge.

declare axiom AL_count
  (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
  (O <: DS2.SOracle {-A, -CountH, -CountS}) :
  hoare [A(CountH(H), G, CountS(O)).forge :
         CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS].

declare axiom AL_countG
  (H <: DS2.POracle1 {-A, -CountG}) (G <: DS2.POracle2 {-A, -CountG})
  (O <: DS2.SOracle {-A, -CountG}) :
  hoare [A(H, CountG(G), O).forge : CountG.c = 0 ==> CountG.c <= qG].

declare axiom qH_ge0 : 0 <= qH.
declare axiom qG_ge0 : 0 <= qG.
declare axiom qS_ge0 : 0 <= qS.
declare axiom qXA_dom  : qG <= MP.T.qXA.
declare axiom qXC_dom  : qH <= MP.T.qXC.
declare axiom qHtr_dom : qH + 1 <= MP.T.qHtr.
declare axiom qHmu_dom : qH <= MP.T.qHmu.
declare axiom qHct_dom : qH <= MP.T.qHct.
declare axiom qS_dom   : qS <= MP.T.qS.

(* WrapF(A) makes no oracle query: it terminates and keeps the query bounds of A *)
lemma WrapF_ll
  (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}) :
  islossless H1.get => islossless H2.get => islossless O.sign =>
  islossless WrapF(A, H1, H2, O).forge.
proof.
move=> h1 h2 h3; proc; call (AL_ll H1 H2 O h1 h2 h3).
by auto => />; exact dkpat_ll.
qed.

lemma WrapF_count
  (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
  (O <: DS2.SOracle {-A, -CountH, -CountS}) :
  hoare [WrapF(A, CountH(H), G, CountS(O)).forge :
         CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS].
proof. by proc; call (AL_count H G O); auto. qed.

lemma WrapF_countG
  (H <: DS2.POracle1 {-A, -CountG}) (G <: DS2.POracle2 {-A, -CountG})
  (O <: DS2.SOracle {-A, -CountG}) :
  hoare [WrapF(A, H, CountG(G), O).forge : CountG.c = 0 ==> CountG.c <= qG].
proof. by proc; call (AL_countG H G O); auto. qed.

(* The bridge: in G4, ExpandS reads the hidden oracle RO_S only, which is
   fresh at key generation and not read afterwards: the leakage of key
   generation is simulated from the public key by WrapF *)
lemma G4L_G4W &m :
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS4L, A).main() @ &m :
       res \/ bad5 RoutedH.tr RO_rest.RO.m St5.epsp St5.r1 RO_rhopp.RO.m] =
  Pr[DS2.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS4, WrapF(A)).main() @ &m :
       res \/ bad5 RoutedH.tr RO_rest.RO.m St5.epsp St5.r1 RO_rhopp.RO.m].
proof.
byequiv (: ={glob A, glob XOFA_O} ==>
           ={res, RoutedH.tr, RO_rest.RO.m, St5.epsp, St5.r1, RO_rhopp.RO.m}) => //; proc.
inline{1} MLDSA_RO_DS4L(RoutedH, DS2.RO2.RO).keygen.
inline{2} MLDSA_RO_DS4(RoutedH, DS2.RO2.RO).keygen.
inline{2} WrapF(A, RoutedH, DS2.RO2.RO, DS2.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS4, WrapF(A)).O).forge.
(* the pattern of WrapF is drawn right after ExpandS *)
swap{2} 23 -8.
outline{1} [15 .. 16] by { (s1, s2, sl) <@ ESL3.sample(cS); }.
outline{2} [14 .. 15] by { (s1, s2, lp) <@ ESplit.sample(cS); }.
inline{1} MLDSA_RO_DS4L(RoutedH, DS2.RO2.RO).verify; wp.
call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
wp; call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, RO_rhopp.RO.m, RO_v.RO.m, St5.epsp, St5.r1} /\
            DS2L.EUF_CMA.sk{1} = DS2.EUF_CMA.sk{2} /\ DS2L.EUF_CMA.qs{1} = DS2.EUF_CMA.qs{2}).
+ by proc; call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, RO_rhopp.RO.m, RO_v.RO.m});
     [sim | auto].
+ by sim.
+ by sim.
wp; call (: true); 1: by sim.
wp; call (: ={glob RoutedH}); 1: by sim.
ecall{2} (pkEncode_corr rho{2} t1{2}); ecall{1} (pkEncode_corr rho{1} t1{1}).
wp; call ESL3_ESplit.
call (: ={glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
inline *; auto => />.
by move=> *; rewrite pk_rho_enc.
qed.


(* The FIPS 204 scheme with the leakage of key generation given to the
   adversary (keygen_derand_leak): the bound of [mldsa_secure], for the
   adversary [WrapF(A)] which simulates that leakage from the public key *)
lemma mldsa_secure_L (eps : real) &m :
  (forall r, mu1 drnd r <= eps) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DSL, A).main() @ &m : res] <=
    (* MLWE *)
    `|Pr[MP.SD.RqMLWE.GameL(MP.SD.RedMLWE(MP.SD.RedNMA(MP.SD.RedXOF(MP.RedMLDSA(B(WrapF(A))))),
                                          MP.SD.FSaCR.DSS.PRO.RO)).main() @ &m : res] -
      Pr[MP.SD.RqMLWE.GameR(MP.SD.RedMLWE(MP.SD.RedNMA(MP.SD.RedXOF(MP.RedMLDSA(B(WrapF(A))))),
                                          MP.SD.FSaCR.DSS.PRO.RO)).main() @ &m : res]|
    (* SelfTargetMSIS *)
  + Pr[MP.SD.RqStMSIS.Std.Game(
         MP.SD.RqStMSIS.RedStd(MP.SD.FiberSamplerRej,
                               MP.SD.RedMSIS(MP.SD.RedNMA(MP.SD.RedXOF(MP.RedMLDSA(B(WrapF(A))))))),
         MP.SD.RqStMSIS.Std.PRO.RO).main() @ &m : res]
    (* Fiat-Shamir with aborts: the leakage of the rejected iterations
       (with c~ leaked at every iteration, the Hct queries are the queries
       to the oracle of the chain: [MP.T.qHct], which, like [MP.T.qXC]
       before, only has to dominate the SHAKE256 bound [qH], [qHct_dom]) *)
  + ((lvec + kvec + kvec + 2)%r * MP.T.qS%r * ((MP.T.qHct + 2) + MP.T.qS + 1)%r * MP.eps_comm / (1%r - MP.SD.p_rej) +
     MP.T.qS%r * MP.eps_comm * (MP.T.qS%r + 1%r) / (2%r * (1%r - MP.SD.p_rej) ^ 2))
  + MP.eps_check
    (* collisions of the hash functions of the target *)
  + MP.bound_ct + MP.bound_mu
    (* the hops: the separation of SHAKE256 into independent oracles and the
       hedged randomness *)
  + (2 * (qH + qS * (1 + kappa_max)) + qS * (qS + qH + 1) + 6)%r * p512 + (3 * qH + qS + 4)%r * p256 +
    (qS * (qS - 1))%r / 2%r * eps.
proof.
move=> hmu.
have h1 := hop1L A qH qS &m qH_ge0 qS_ge0 AL_count.
have h4 := hop4L A qH qS &m qH_ge0 qS_ge0 AL_ll AL_count.
have h51 := hop5_1L A &m.
have hb := G4L_G4W &m.
have h52 := hop5_2 (WrapF(A)) &m WrapF_ll.
have hbad := hop5_bad (WrapF(A)) qH qS &m qH_ge0 qS_ge0 WrapF_count.
have hor : Pr[DS2.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS5R, WrapF(A)).main() @ &m :
               res \/ bad5 RoutedH.tr RO_rest.RO.m St5.epsp St5.r1 RO_lp.RO.m \/ rcoll RO_lp.RO.m] <=
           Pr[DS2.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS5R, WrapF(A)).main() @ &m : res] +
           Pr[DS2.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS5R, WrapF(A)).main() @ &m : bad5 RoutedH.tr RO_rest.RO.m St5.epsp St5.r1 RO_lp.RO.m \/ rcoll RO_lp.RO.m]
  by rewrite Pr[mu_or]; smt(mu_bounded).
rewrite (G5_G6 (WrapF(A)) &m) (G6_G7 (WrapF(A)) &m) (G7_G8 (WrapF(A)) &m) (G8_G9 (WrapF(A)) &m)
        (G9_G10 (WrapF(A)) &m) (G10_G11 (WrapF(A)) &m) (G11_G12 (WrapF(A)) &m) (G12_G13 (WrapF(A)) &m)
        (G13_G14 (WrapF(A)) &m) (G14_G15 (WrapF(A)) &m) (G15_G16 (WrapF(A)) &m) in hor.
have h17 := hop17 (WrapF(A)) qH qS eps &m qS_ge0 hmu WrapF_ll WrapF_count.
rewrite (G17_B (WrapF(A)) &m) in h17.
have h2 := DST_target (WrapF(A)) WrapF_ll WrapF_count WrapF_countG qH_ge0 qG_ge0 qS_ge0 qXA_dom qXC_dom qHtr_dom qHmu_dom qHct_dom qS_dom &m.
have h3 := MP.MLDSA_secure (B(WrapF(A))) (B_bound (WrapF(A)) WrapF_ll WrapF_count WrapF_countG qH_ge0 qG_ge0 qS_ge0 qXA_dom qXC_dom qHtr_dom qHmu_dom qHct_dom qS_dom) (B_ll (WrapF(A)) WrapF_ll WrapF_count WrapF_countG qH_ge0 qG_ge0 qS_ge0 qXA_dom qXC_dom qHtr_dom qHmu_dom qHct_dom qS_dom) &m.
have -> : (2 * (qH + qS * (1 + kappa_max)) + qS * (qS + qH + 1) + 6)%r * p512 =
          (qH + qS * (1 + kappa_max) + 2)%r * p512 +
          (2%r * p512 + (qH + qS * (1 + kappa_max) + 2)%r * p512 + (qS * (qS + qH + 1))%r * p512).
+ by rewrite !fromintD !fromintM; ring.
smt().
qed.

end section.

end MLDSA_Security_L.
