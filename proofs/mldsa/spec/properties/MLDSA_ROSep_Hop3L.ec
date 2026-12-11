require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_Hop2L.
require import Leakage.

(* Hop 3 with the leakage of key generation given to the adversary *)

abstract theory MLDSA_ROSep_Hop3L.

clone include MLDSA_ROSep_Hop2L.MLDSA_ROSep_Hop2L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

hoare keygen_factsL : MLDSA_RO_DSL(RoutedH, DS2.RO2.RO).keygen :
  !RoutedH.trset /\ !RoutedH.bad /\ DS5.RO3.RO.m = empty /\ RO_rest.RO.m = empty
  ==> RoutedH.trset /\ Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list res.`2))) = RoutedH.tr /\
      DS5.RO3.RO.m.[res.`1.`1] = Some RoutedH.tr /\
      (!RoutedH.bad => take 64 (BytesPK.to_list res.`1.`1) <> Bytes64.to_list RoutedH.tr).
proof.
proc; inline MLDSA_RO(RoutedH, DS2.RO2.RO).keygen_derand_leak; wp; ecall (skEncode_tr tr); wp;
  ecall (squeeze_pk_set pk0); call (: true); 1: by conseq />.
conseq (: _ ==> !RoutedH.trset).
+ by move=> &hr _ ts k0 lk r0 a b c hts p /=; rewrite hts /= => r1 bd t0 ts0 m [hts0] [->] [hm hb];
     rewrite Bytes64.to_listK => s /= ->.
wp; ecall (expandSL_pre rhop); call (: true); 1: by conseq />.
wp; call squeeze_short; wp; rnd; auto => />.
by move=> &hr _ _ e _; have /= H := param_sets; smt(mem_empty).
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -RoutedH,
  -DS5.RO2.RO, -DS5.RO3.RO, -DS5.RO4.RO, -DS5.RO5.RO, -RO_rest.RO, -RO_pad.RO }.

lemma hop3L_uptobad &m :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res \/ RoutedH.bad] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
       res \/ RoutedH.bad \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m].
proof.
move=> A_ll.
byequiv (: ={glob A, glob XOFA_O, glob XOFS_O} ==>
           res{1} \/ RoutedH.bad{1} =>
           res{2} \/ RoutedH.bad{2} \/ mapbad RoutedH.tr{2} DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}) => //.
proc; inline{1} MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).keygen.
seq 6 4 : (={glob A, glob XOFA_O, glob XOFS_O, glob RoutedH, glob DS2.RO2.RO, pk, DS2L.EUF_CMA.sk,
              DS2L.EUF_CMA.qs} /\ RoutedH.trset{2} /\
           Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list DS2L.EUF_CMA.sk{2}))) = RoutedH.tr{2} /\
           DS5.RO3.RO.m{2}.[pk{2}.`1] = Some RoutedH.tr{2} /\
           (!RoutedH.bad{2} => take 64 (BytesPK.to_list pk{2}.`1) <> Bytes64.to_list RoutedH.tr{2})).
+ wp; call (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} /\ !RoutedH.trset{2} /\
              !RoutedH.bad{2} /\ DS5.RO3.RO.m{2} = empty /\ RO_rest.RO.m{2} = empty
              ==> ={res, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} /\ RoutedH.trset{2} /\
                  Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list res{2}.`2))) = RoutedH.tr{2} /\
                  DS5.RO3.RO.m{2}.[res{2}.`1.`1] = Some RoutedH.tr{2} /\
                  (!RoutedH.bad{2} =>
                   take 64 (BytesPK.to_list res{2}.`1.`1) <> Bytes64.to_list RoutedH.tr{2})).
  + by conseq (: ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O} ==>
                 ={res, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O}) _ keygen_factsL => //;
       proc; sim.
  by inline *; auto => /> /#.
exlim RoutedH.tr{2}, pk{2}.`1 => t p.
seq 1 1 : (={pk} /\ pk{2}.`1 = p /\ RoutedH.trset{2} /\ RoutedH.tr{2} = t /\ DS5.RO3.RO.m{2}.[p] = Some t /\
           (!(RoutedH.bad{2} \/ mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}) =>
            ={m, s, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, DS2L.EUF_CMA.qs} /\
            take 64 (BytesPK.to_list p) <> Bytes64.to_list t)).
+ call (: RoutedH.bad \/ mapbad t DS5.RO4.RO.m DS5.RO5.RO.m,
          ={glob RoutedH, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O, DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs} /\
          RoutedH.trset{2} /\ RoutedH.tr{2} = t /\
          Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list DS2L.EUF_CMA.sk{2}))) = t /\
          DS5.RO3.RO.m{2}.[p] = Some t /\ take 64 (BytesPK.to_list p) <> Bytes64.to_list t,
          RoutedH.trset{2} /\ RoutedH.tr{2} = t /\ DS5.RO3.RO.m{2}.[p] = Some t).
  + by move=> H1 H2 O hO h2 h1; apply (A_ll H1 H2 O).
  + proc; exlim RoutedH.bad{2} => bb.
    call (: ={sk, m, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O} /\ RoutedH.trset{2} /\
            RoutedH.tr{2} = t /\ RoutedH.bad{2} = bb /\
            Bytes64.of_list (take 64 (drop 64 (BytesSK.to_list sk{2}))) = t /\
            DS5.RO3.RO.m{2}.[p] = Some t /\ !mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}
            ==> (!mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} =>
                 ={res, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O}) /\
                RoutedH.trset{2} /\ RoutedH.tr{2} = t /\ RoutedH.bad{2} = bb /\
                DS5.RO3.RO.m{2}.[p] = Some t).
    + by conseq sign_eq _ (sign2_inv false bb t p) => /#.
    by auto => /> /#.
  + move=> &2 _; conseq (: true ==> true) => //; proc.
    inline MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).sign; wp.
    by call (sign_ll RoutedH RoutedH_get_ll sib_RoutedH_ll); auto => />; exact drnd_ll.
  + by move=> _; proc;
       call (: (RoutedH.bad \/ mapbad t DS5.RO4.RO.m DS5.RO5.RO.m) /\ RoutedH.trset /\
               RoutedH.tr = t /\ DS5.RO3.RO.m.[p] = Some t
               ==> (RoutedH.bad \/ mapbad t DS5.RO4.RO.m DS5.RO5.RO.m) /\ RoutedH.trset /\
                   RoutedH.tr = t /\ DS5.RO3.RO.m.[p] = Some t);
       [conseq sign2_ll (sign2_B t p) | auto].
  + by proc; auto => /> /#.
  + by move=> &2 _; conseq (: true ==> true) => //; islossless; exact W8.dword_ll.
  + by move=> _; proc; auto => /> *; exact W8.dword_ll.
  + exlim RoutedH.bad{2} => bb.
    conseq (: ={x, glob RoutedH} ==> ={res, glob RoutedH}) _ (get_inv false bb t p).
    + by move=> &1 &2 />.
    + by move=> &1 &2 /> *; case: (bad_R \/ mapbad t m_R3 m_R4) => //=.
    by sim.
  + by move=> &2 _; conseq RoutedH_get_ll.
  + by move=> _; conseq RoutedH_get_ll (get_B t p).
  by skip => /> /#.
inline{1} MLDSA_RO_DS1L(RoutedH, DS2.RO2.RO).verify.
inline{2} MLDSA_RO_DS2L(RoutedH, DS2.RO2.RO).verify; wp.
case (RoutedH.bad{2} \/ mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}).
+ conseq (: _ ==> (RoutedH.bad{2} \/ mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2}) /\ RoutedH.tr{2} = t);
    1: smt().
  call{2} (: (RoutedH.bad \/ mapbad t DS5.RO4.RO.m DS5.RO5.RO.m) /\ RoutedH.trset /\ RoutedH.tr = t
             ==> (RoutedH.bad \/ mapbad t DS5.RO4.RO.m DS5.RO5.RO.m) /\ RoutedH.trset /\ RoutedH.tr = t);
    1: by conseq verify2_ll (verify2_B t).
  call{1} (: true ==> true);
    1: by proc; wp; call (Squeeze_ll RoutedH RoutedH_get_ll); wp;
          call (verify_ll RoutedH RoutedH_get_ll sib_RoutedH_ll); auto.
  by auto => /> /#.
case (take 64 (BytesCT.to_list (BytesCT.init (fun ii => BytesSig."_.[_]" s{2} ii))) = Bytes64.to_list t).
+ call (: ={pk, m, sigma, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O} /\ pk{2} = p /\
          RoutedH.trset{2} /\ RoutedH.tr{2} = t /\ DS5.RO3.RO.m{2}.[p] = Some t /\
          take 64 (BytesPK.to_list p) <> Bytes64.to_list t /\
          take 64 (BytesCT.to_list (BytesCT.init (fun ii => BytesSig."_.[_]" sigma{2} ii))) =
          Bytes64.to_list t /\ RoutedH.trset{1} /\ RoutedH.bad{1} = false
          ==> (!mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} => ={res}) /\ RoutedH.bad{1} = false);
    1: by conseq (verify_eq_ct p t) (verify_keep false) _ => /#.
  by auto => /> /#.
call (: ={pk, m, sigma, glob RoutedH, glob DS2.RO2.RO, glob XOFA_O} /\ pk{2} = p /\
        RoutedH.trset{2} /\ RoutedH.tr{2} = t /\ DS5.RO3.RO.m{2}.[p] = Some t /\
        take 64 (BytesPK.to_list p) <> Bytes64.to_list t /\
        take 64 (BytesCT.to_list (BytesCT.init (fun ii => BytesSig."_.[_]" sigma{2} ii))) <>
        Bytes64.to_list t /\ RoutedH.trset{1} /\ RoutedH.bad{1} = false
        ==> (!mapbad t DS5.RO4.RO.m{2} DS5.RO5.RO.m{2} => ={res}) /\ RoutedH.bad{1} = false);
  1: by conseq (verify_eq_nct p t) (verify_keep false) _ => /#.
by auto => /> /#.
qed.

(* bad of hop 2 silences the game once set; bounded here in G2, where key generation is unchanged *)
local lemma hop3L_bad &m :
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m : RoutedH.bad] <= 2%r * p512.
proof.
byphoare => //; proc; seq 4 : RoutedH.bad (2%r * p512) 1%r 1%r 0%r RoutedH.trset.
+ by call keygen_trsetL; inline *; auto.
+ by call keygen_badL; inline *; auto.
+ by conseq (: _ ==> true) => //.
+ hoare; call (: true); 1: by conseq />.
  call (: RoutedH.trset /\ !RoutedH.bad); last by auto => /#.
  + by proc; call (sign2_keep false); auto => /#.
  + by proc; auto.
  + by conseq (get_keep false) => /#.
by [].
qed.

(* Hops 2 and 3: the scheme queries Htr, Hmu, Hct and XC directly.
   mapbad is carried, not bounded in G2: there the hidden inputs K || rnd || mu and rho'' || n
   still go through the router and reach H_mu when K || rnd = tr or rho'' = tr, so a count of
   H_mu entries in G2 would charge every hidden query. Once the hidden queries leave the router
   (hop 4), each H_mu or H_ct entry comes from the adversary or from a direct scheme query. *)
lemma hop3L &m :
  (forall (H1 <: DS2.POracle1 {-A}) (H2 <: DS2.POracle2 {-A}) (O <: DS2.SOracle {-A}),
     islossless H1.get => islossless H2.get => islossless O.sign =>
     islossless A(H1, H2, O).forge) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
       res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] + 2%r * p512.
proof.
move=> A_ll; have h2 := hop2L_uptobad A &m A_ll.
have h3 := hop3L_uptobad &m A_ll.
have h4 := hop3L_bad &m.
have h5 : Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
             res \/ RoutedH.bad \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] <=
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
             (res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m) \/ RoutedH.bad]
  by rewrite Pr[mu_sub] => /#.
have h6 : Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
             (res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m) \/ RoutedH.bad] <=
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m :
             res \/ mapbad RoutedH.tr DS5.RO4.RO.m DS5.RO5.RO.m] +
          Pr[DS2L.EUF_CMA(RoutedH, DS2.RO2.RO, MLDSA_RO_DS2L, A).main() @ &m : RoutedH.bad]
  by rewrite Pr[mu_or]; smt(mu_bounded).
smt().
qed.

end section.

end MLDSA_ROSep_Hop3L.
