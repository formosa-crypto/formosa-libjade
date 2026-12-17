require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop17.
from Spec require import MLDSA_RO MLDSA_ROSep MLDSA_ROSep_Hop1 MLDSA_ROSep_Hop2 MLDSA_ROSep_Hop3.
from Spec require import MLDSA_ROSep_Hop4 MLDSA_ROSep_Hop5 MLDSA_ROSep_Hop6 MLDSA_ROSep_Hop7
  MLDSA_ROSep_Hop8.
from Spec require import MLDSA_ROSep_Hop9 MLDSA_ROSep_Hop10 MLDSA_ROSep_Hop11 MLDSA_ROSep_Hop12
  MLDSA_ROSep_Hop13.
from Spec require import MLDSA_ROSep_Hop14 MLDSA_ROSep_Hop15 MLDSA_ROSep_Hop16 MLDSA_ROSep_Hop17.
from Spec require import ConcreteDRing MLDSATargetFIPS.
require import Leakage.
require DS_ROM.

abstract theory MLDSA_ROSep_Hop18.

clone include MLDSA_ROSep_Hop17.MLDSA_ROSep_Hop17.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

import PolyReduce.
import DV DV.MatRq.Vectors DV.MatRq.Matrices.

(*************** The reduction to the target ****************)

(* The queries of the adversary to SHAKE128 (the hops only count SHAKE256,
   CountH, and the signing queries, CountS) *)
module CountG(G : DS2.POracle2) = {
  var c : int
  proc get(x : W8.t list * int) : W8.t = {
    var b;
    c <- c + 1;
    b <@ G.get(x);
    return b;
  }
}.

(* A with its three query counters *)
module CountAG(A : DS2.Adversary)(H1 : DS2.POracle1, H2 : DS2.POracle2, O : DS2.SOracle) = {
  proc forge(pk : BytesPK.t) : W8.t list * BytesSig.t = {
    var r;
    CountH.c <- 0;
    CountG.c <- 0;
    CountS.c <- 0;
    r <@ A(CountH(H1), CountG(H2), CountS(O)).forge(pk);
    return r;
  }
}.

(* B runs A through its query counters (they are not used by B; they make
   the query bounds of A, stated on these counters, transfer to B) *)
module B(A : DS2.Adversary)(H1 : DST.POracle1, H2 : DST.POracle2, H3 : DST.POracle3, H4 : DST.POracle4,
                            H5 : DST.POracle5, O : DST.SOracle) = {
  module O' = {
    proc sign(m : W8.t list) : BytesSig.t option * leakage = {
      var rs, sg, s;
      rs <@ O.sign(m);
      sg <- None;
      if (rs.`1 <> None) {
        s <@ SigEncDec.sigEncode((oget rs.`1).`1, l_of_vec (oget rs.`1).`2.`1, poly_of_hints (oget rs.`1).`2.`2);
        sg <- Some s;
      }
      return (sg, rs.`2);
    }
  }

  proc forge(pk : MP.T.PK) : W8.t list * MP.T.Sig = {
    var pkb, m, s, ct, z, h;
    RO_xr.RO.init();
    pkb <@ PkEncDec.pkEncode(pk.`1, poly_of_t1 pk.`2);
    (m, s) <@ Router11(CountAG(A), XAw(H1), XCw(H2), Htrw(H3), H4, Hctw(H5), O').forge(pkb);
    (ct, z, h) <@ SigEncDec.sigDecode(s);
    return (m, (ct, (vec_of_l z, if h = None then [] else hints_of (oget h))));
  }
}.

lemma tfverify_rej :
  phoare [MP.T.MLDSA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO).verify :
          size sig.`2.`2 <> kvec ==> !res] = 1%r.
proof.
conseq tfverify_ll (_ : size sig.`2.`2 <> kvec ==> !res) => //.
proc; call (: true); 1: by conseq />.
wp; do 4! (call (: true); 1: by conseq />).
by auto => /> /#.
qed.

(*************** The leakage of key generation, simulated ****************)

(* The leakage of key generation simulated from the public key: the
   acceptance patterns are drawn by the adversary itself (no oracle query) *)
module (WrapF (A : DS2L.Adversary) : DS2.Adversary)
       (H1 : DS2.POracle1, H2 : DS2.POracle2, O : DS2.SOracle) = {
  proc forge(pk : BytesPK.t) : W8.t list * BytesSig.t = {
    var lp, r;
    lp <$ dkpat;
    r <@ A(H1, H2, O).forge((pk, lcat (rho_leak (pk_dec pk).`1) lp));
    return r;
  }
}.

(* the seed rho is the prefix of the encoded public key *)
lemma pk_rho_enc (r : Bytes32.t) (t1 : polykvec) :
  (pk_dec (BytesPK.of_list (Bytes32.to_list r ++
            flatten (map (fun p => SimpleBitPack p (2 ^ (q_bits - d) - 1)) (KArray.to_list t1))))).`1 = r.
proof. by have := pk_enc_rho r (t1_of t1); rewrite /pk_enc /= t1_ofK. qed.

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

declare module A <: DS2.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO1.RO, -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -DS5.EUF_CMA, -RO_rest.RO,
  -RO_pad.RO, -RO_pad.FRO, -RO_seed.RO, -RO_S.RO, -RO_rhopp.RO, -RO_v.RO, -CountH, -CountS, -St5,
  -RO_lp.RO, -RO_lp.FRO, -St6, -St7, -Router, -RO_y.RO, -DS8.EUF_CMA, -DS10.EUF_CMA, -DS10.RO5.RO,
  -RO_hr.RO, -Router10, -DS11.EUF_CMA, -RO_xc.RO, -RO_xc.FRO, -Router11, -DST.RO1.RO, -DST.RO2.RO,
  -DST.RO3.RO, -DST.RO4.RO, -DST.RO5.RO, -DST.EUF_CMA, -RO_xr.RO, -G13, -Coins, -CountG }.

lemma G17_B &m :
  Pr[G17(A).main() @ &m : res] =
  Pr[DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(A)).main() @ &m : res].
proof.
byequiv (: ={glob A} ==> ={res}) => //.
proc.
inline{2} DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(A)).A.forge.
inline{1} Router11(A, XAw(DST.RO1.RO), XCw(DST.RO2.RO), Htrw(DST.RO3.RO), DST.RO4.RO, Hctw(DST.RO5.RO), G17(A).O).forge.
inline{2} Router11(CountAG(A), XAw(DST.RO1.RO), XCw(DST.RO2.RO), Htrw(DST.RO3.RO), DST.RO4.RO, Hctw(DST.RO5.RO),
                   B(A, DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO,
                     DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(A)).O).O').forge.
inline{2} CountAG(A, Router11(CountAG(A), XAw(DST.RO1.RO), XCw(DST.RO2.RO), Htrw(DST.RO3.RO), DST.RO4.RO,
                              Hctw(DST.RO5.RO),
                              B(A, DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO,
                                DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA,
                                            B(A)).O).O').H,
                 XAw(DST.RO1.RO),
                 B(A, DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO,
                   DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(A)).O).O').forge.
inline{1} V16.verify KG16.keygen.
seq 22 23 : (={ct, z, h, glob DST.RO1.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO, glob DST.RO5.RO} /\
             pk2{1} = pk{2} /\ m{1} = m0{2} /\ m0{1} = m0{2} /\ G13.qs{1} = DST.EUF_CMA.qs{2}).
+ call (: true); 1: by sim.
  wp.
  call (: ={glob DST.RO1.RO, glob RO_xr.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO, glob DST.RO5.RO,
            RO_rest.RO.m, RO_pad.RO.m, RO_hr.RO.m, Router11.tr} /\
          G13.qs{1} = DST.EUF_CMA.qs{2} /\ G13.sk{1} = DST.EUF_CMA.sk{2}).
  + proc; inline{1} Sign17.sign; inline{2} 2;
      inline{2} DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(A)).O.sign.
    seq 4 6 : (={rs, glob DST.RO1.RO, glob RO_xr.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO,
                 glob DST.RO5.RO, RO_rest.RO.m, RO_pad.RO.m, RO_hr.RO.m, Router11.tr} /\
               G13.qs{1} = DST.EUF_CMA.qs{2} /\ G13.sk{1} = DST.EUF_CMA.sk{2}).
    + wp; call (: ={glob DST.RO1.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO, glob DST.RO5.RO});
        1: by sim.
      by auto.
    by sp; if => //; [wp; call (: true); [sim | auto => />] | auto => />].
  + by proc*; inline{2} 1; wp; call (: ={glob DST.RO1.RO, glob RO_xr.RO}); [sim | auto].
  + by proc*; inline{2} 1; wp;
      call (: ={glob DST.RO1.RO, glob RO_xr.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO,
                glob DST.RO5.RO, RO_rest.RO.m, RO_pad.RO.m, RO_hr.RO.m, Router11.tr}); [sim | auto].
  wp; call (: ={glob DST.RO3.RO}); 1: by sim.
  inline{1} RO_rest.RO.init RO_pad.RO.init RO_hr.RO.init;
    inline{2} RO_rest.RO.init RO_pad.RO.init RO_hr.RO.init RO_xr.RO.init; wp.
  call (: true); 1: by sim.
  wp; call (: ={glob DST.RO1.RO, glob DST.RO3.RO} ==> ={res, glob DST.RO1.RO, glob DST.RO3.RO}); 1: by sim.
  by inline *; auto => />.
sp 1 1.
if{1}.
+ wp; call (: ={glob DST.RO1.RO, glob DST.RO2.RO, glob DST.RO3.RO, glob DST.RO4.RO, glob DST.RO5.RO}); 1: by sim.
  by auto => /> /#.
by wp; call{2} tfverify_rej; auto => />; smt(gt0_k).
qed.

end section.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO1.RO, -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -DS5.EUF_CMA, -RO_rest.RO,
  -RO_pad.RO, -RO_pad.FRO, -RO_seed.RO, -RO_S.RO, -RO_rhopp.RO, -RO_v.RO, -CountH, -CountS, -St5,
  -RO_lp.RO, -RO_lp.FRO, -St6, -St7, -Router, -RO_y.RO, -DS8.EUF_CMA, -DS10.EUF_CMA, -DS10.RO5.RO,
  -RO_hr.RO, -Router10, -DS11.EUF_CMA, -RO_xc.RO, -RO_xc.FRO, -Router11, -DST.RO1.RO, -DST.RO2.RO,
  -DST.RO3.RO, -DST.RO4.RO, -DST.RO5.RO, -DST.EUF_CMA, -RO_xr.RO, -G13, -Coins, -CountG }.

(* WrapF(A) makes no oracle query: it terminates and keeps the query bounds of A *)
lemma WrapF_ll :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
    islossless H1.get => islossless H2.get => islossless O.sign =>
    islossless WrapF(A, H1, H2, O).forge.
proof.
move=> A_ll H1 H2 O h1 h2 h3; proc; call (A_ll H1 H2 O h1 h2 h3).
by auto => />; exact dkpat_ll.
qed.

lemma WrapF_count (qH qS : int) :
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
         (O <: DS2.SOracle {-A, -CountH, -CountS}),
    hoare [WrapF(A, CountH(H), G, CountS(O)).forge :
             CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS].
proof. by move=> A_count H G O; proc; call (A_count H G O); auto. qed.

lemma WrapF_countG (qG : int) :
  (forall (H <: DS2.POracle1 {-A, -CountG}) (G <: DS2.POracle2 {-A, -CountG})
          (O <: DS2.SOracle {-A, -CountG}),
     hoare [A(H, CountG(G), O).forge : CountG.c = 0 ==> CountG.c <= qG]) =>
  forall (H <: DS2.POracle1 {-A, -CountG}) (G <: DS2.POracle2 {-A, -CountG})
         (O <: DS2.SOracle {-A, -CountG}),
    hoare [WrapF(A, H, CountG(G), O).forge : CountG.c = 0 ==> CountG.c <= qG].
proof. by move=> A_countG H G O; proc; call (A_countG H G O); auto. qed.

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

(* The FIPS 204 scheme with hedged signing and the leakage of key generation
   given to the adversary, against the target with the reduction B, run on
   WrapF(A) which simulates that leakage from the public key *)
lemma mldsa_euf_cma (qH qS : int) (eps : real) &m : 0 <= qH => 0 <= qS => (forall r, mu1 drnd r <= eps) =>
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS, A).main() @ &m : res] <=
  Pr[DST.EUF_CMA(DST.RO1.RO, DST.RO2.RO, DST.RO3.RO, DST.RO4.RO, DST.RO5.RO, MP.T.MLDSA, B(WrapF(A))).main() @ &m : res] +
  (2 * (qH + qS * (1 + kappa_max)) + qS * (qS + qH + 1) + 6)%r * p512 + (3 * qH + qS + 4)%r * p256 +
  (qS * (qS - 1))%r / 2%r * eps.
proof.
move=> hqH hqS hmu A_ll A_count.
have WA_ll := WrapF_ll A_ll.
have WA_count := WrapF_count qH qS A_count.
have h1 := hop1 A qH qS &m hqH hqS A_count.
have h4 := hop4 A qH qS &m hqH hqS A_ll A_count.
have h51 := hop5_1 A &m.
have hb := G4L_G4W &m.
have h11 := hop11 (WrapF(A)) qH qS &m hqH hqS WA_ll WA_count.
have h17 := hop17 (WrapF(A)) qH qS eps &m hqS hmu WA_ll WA_count.
rewrite (G11_G12 (WrapF(A)) &m) (G12_G13 (WrapF(A)) &m) (G13_G14 (WrapF(A)) &m) (G14_G15 (WrapF(A)) &m)
        (G15_G16 (WrapF(A)) &m) in h11.
rewrite -(G17_B (WrapF(A)) &m).
have -> : (2 * (qH + qS * (1 + kappa_max)) + qS * (qS + qH + 1) + 6)%r * p512 =
          (qH + qS * (1 + kappa_max) + 2)%r * p512 +
          (2%r * p512 + (qH + qS * (1 + kappa_max) + 2)%r * p512 + (qS * (qS + qH + 1))%r * p512).
+ by rewrite !fromintD !fromintM; ring.
smt().
qed.

end section.

end MLDSA_ROSep_Hop18.
