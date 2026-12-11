require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_ROSep_L.
require import Leakage.

(* Hop 1 with the leakage of key generation given to the adversary *)

abstract theory MLDSA_ROSep_Hop1L.

clone include MLDSA_ROSep_L.MLDSA_ROSep_L.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

(*************** Key generation queries no H_ct-length input ****************)

ehoare RejBoundedPolyL_norel (v : xreal) : RejBoundedPolyL(XOFS_O(DS2.RO1.RO)).sample :
  (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v
  ==> (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v.
proof.
proc; while ((norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v);
  [by move=> &hr; apply xle_cxr_r | | by inline *; auto].
seq 1 : ((norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v).
+ by call (XOFS_next_norel v); skip => &hr; apply xle_cxr_r.
by auto.
qed.

ehoare ExpandSL_norel (v : xreal) : ExpandSL(XOFS_O(DS2.RO1.RO)).sample :
  (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v
  ==> (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v.
proof.
proc; while ((norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v).
+ by move=> &hr; apply xle_cxr_r.
+ by wp; call (RejBoundedPolyL_norel v); auto => &hr; apply xle_cxr => />.
wp; while ((norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v);
  [by move=> &hr; apply xle_cxr_r | | by auto].
by wp; call (RejBoundedPolyL_norel v); auto => &hr; apply xle_cxr => />.
qed.

ehoare keygen_norelL (v : xreal) : MLDSA_RO_DSL(DS2.RO1.RO, DS2.RO2.RO).keygen :
  (DS2.RO1.RO.m = empty) `|` v
  ==> (inv_m DS2.RO1.RO.m res.`1.`1 /\ norel DS2.RO1.RO.m) `|` v.
proof.
proc; inline MLDSA_RO(DS2.RO1.RO, DS2.RO2.RO).keygen_derand_leak; wp.
call /(fun y => (inv_m DS2.RO1.RO.m pk0 /\ norel DS2.RO1.RO.m) `|` y) (skEncode_e v).
seq 13 : ((norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` v).
+ call /(fun y => (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` y) (pkEncode_e v).
  wp; call (ExpandSL_norel v).
  call /(fun y => (norel DS2.RO1.RO.m /\ allsize DS2.RO1.RO.m) `|` y) (ExpandA_e v); wp.
  seq 3 : ((DS2.RO1.RO.m = empty) `|` v).
  + auto => &hr /=; apply xle_cxr_r => hm.
    have hll : is_lossless dxi by rewrite /dxi; apply dmap_ll; apply dlist_ll; apply W8.dword_ll.
    by rewrite hm /= EpC hll.
  exlim epsp => e_; call /(fun y => y) (Squeeze_norel (Bytes34.to_list e_) 128 v).
  by skip => &hr /=; apply xle_cxr => /> *; rewrite /norel /allsize;
     smt(mem_empty w1_bytes_big Bytes34.size_to_list).
wp; exlim pk0 => pk_.
call /(fun y => (pk0 = pk_) `|` y) (Squeeze_norel (BytesPK.to_list pk_) 64 v).
+ by move=> &hr /=; apply xle_cxr => />.
by skip => &hr /=; apply xle_cxr => /> *; have /= := key_sizes; smt(pk_len_nrel).
qed.

ehoare verify_badL (pk0 : BytesPK.t) : MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).verify :
  (inv_m DS2.RO1.RO.m pk0 /\ pk.`1 = pk0) `|` (b2r (coll DS2.RO1.RO.m pk0) + 2%r * p512)%xr
  ==> (MLDSA_RO_DS1.bad)%xr.
proof.
proc; wp; call (verify_bad pk0).
by skip => &hr; apply xle_cxr => />.
qed.

section.

declare module A <: DS2L.Adversary {
  -DS2.RO1.RO, -DS2.RO2.RO, -DS2.EUF_CMA, -DS2L.EUF_CMA, -XOFA_O, -XOFS_O, -MLDSA_RO_DS1, -CountH, -CountS }.

local equiv verify_rel :
  MLDSA_RO_DSL(DS2.RO1.RO, DS2.RO2.RO).verify ~ MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).verify :
  ={pk, m, glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O} /\ s{1} = sigma{2} ==>
  res{1} => res{2} \/ MLDSA_RO_DS1.bad{2}.
proof.
proc; inline{1} 1; inline{2} 1.
wp; call{2} Squeeze_RO1_ll; wp.
call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O}); 1: by sim.
by auto => /> /#.
qed.

lemma hop1L_uptobad &m :
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DSL, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] +
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : MLDSA_RO_DS1.bad].
proof.
have h1 : Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DSL, A).main() @ &m : res] <=
          Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m :
             res \/ MLDSA_RO_DS1.bad].
+ byequiv (: ={glob A, glob XOFA_O, glob XOFS_O} ==>
             res{1} => res{2} \/ MLDSA_RO_DS1.bad{2}) => //.
  proc.
  seq 5 5 : (={pk, m, s, glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O, DS2L.EUF_CMA.qs}).
  + call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O,
              DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs}).
    + by sim.
    + by sim.
    + by proc; inline *; sim.
    inline{2} 4; wp.
    call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O}); 1: by sim.
    by inline *; auto.
  by wp; call verify_rel; auto => /> /#.
have h2 : Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m :
             res \/ MLDSA_RO_DS1.bad] <=
          Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] +
          Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : MLDSA_RO_DS1.bad].
+ by rewrite Pr[mu_or]; smt(mu_bounded).
smt().
qed.

local ehoare CountS_signL (qH qS : int) :
  CountS(DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).O).sign :
  pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv
  ==> pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv.
proof.
proc; inline DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).O.sign
             MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).sign; wp.
exlim MLDSA_RO_DS1.pkv, CountH.c, CountS.c => pk0 ch cs.
call /(fun y => (MLDSA_RO_DS1.pkv = pk0 /\ CountH.c = ch /\ CountS.c = cs + 1) `|`
                (if ch <= qH /\ cs + 1 <= qS then y else 0%xr))
     (sign_coll pk0 ((qH - ch)%r * p512 +
                     (qS - (cs + 1))%r * ((1 + kappa_max)%r * p512) + 2%r * p512)).
+ move=> &hr; apply xle_cxr_r => [#] hpk hch hcs; rewrite /pot hpk hch hcs.
  case: (ch <= qH /\ cs + 1 <= qS) => hok //=.
  by apply xle_cxr => /> *; apply le_pos; smt(kappa_max_bnd).
auto => &hr /=; apply xle_cxr_r => [#] ->> ->> ->>; rewrite EpC drnd_ll /pot smul1m /=.
case: (CountH.c{hr} <= qH /\ CountS.c{hr} + 1 <= qS) => hok /=; last by apply xle0x.
have -> /= : CountH.c{hr} <= qH /\ CountS.c{hr} <= qS by smt().
apply xle_cxr => /> hinv _; have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
by split; [smt(RealOrder.mulr_ge0 kappa_max_bnd) | apply le_pos; smt(kappa_max_bnd)].
qed.

local lemma bad_okL (qH qS : int) &m : 0 <= qH => 0 <= qS =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
     MLDSA_RO_DS1.bad /\ CountH.c <= qH /\ CountS.c <= qS] <=
  qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512.
proof.
move=> hqH hqS; byehoare => //; last first.
+ have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
  by smt(RealOrder.mulr_ge0 kappa_max_bnd).
proc; inline MLDSA_RO_DS1L(DS2.RO1.RO, DS2.RO2.RO).keygen.
seq 6 : ((pk.`1 = MLDSA_RO_DS1.pkv /\ inv_m DS2.RO1.RO.m MLDSA_RO_DS1.pkv /\
          norel DS2.RO1.RO.m) `|`
         (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512)%xr).
+ wp; call /(fun y => y)
           (keygen_norelL (qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) +
                          2%r * p512)%xr).
  by inline *; auto.
seq 1 : ((pk.`1 = MLDSA_RO_DS1.pkv) `|`
         pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv).
+ inline DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).A.forge; wp.
  call /(fun y => (pk.`1 = MLDSA_RO_DS1.pkv) `|` y)
       (: pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv
          ==> pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv).
  + proc (pot qH qS CountH.c CountS.c DS2.RO1.RO.m MLDSA_RO_DS1.pkv).
    + by move=> &hr.
    + by move=> &hr.
    + by apply (CountS_signL qH qS).
    + by apply (RO2_get_pot qH qS).
    by apply (CountH_get qH qS).
  auto => &hr /=; apply xle_cxr_r => [#] hpk hinv hn; rewrite /pot hqH hqS /=.
  have -> /= : !coll DS2.RO1.RO.m{hr} MLDSA_RO_DS1.pkv{hr}.
  + by apply/negP => -[x [hx [hxm _]]]; move: (hn x hxm); rewrite hx.
  by rewrite hpk hinv.
exlim MLDSA_RO_DS1.pkv, CountH.c, CountS.c => pk0 ch cs.
call /(fun y => (MLDSA_RO_DS1.pkv = pk0 /\ CountH.c = ch /\ CountS.c = cs) `|`
                (if ch <= qH /\ cs <= qS then y else 0%xr))
     (verify_badL pk0).
+ by move=> &hr; apply xle_cxr_r => [#] _ -> ->; case: (ch <= qH /\ cs <= qS) => hok /=.
skip => &hr /=; apply xle_cxr_r => [#] ->> ->> ->> hpk; rewrite /pot /=.
case: (CountH.c{hr} <= qH /\ CountS.c{hr} <= qS) => hok //=.
apply xle_cxr => /> hinv _; have hp : 0%r <= p512 by smt(RealOrder.expr_ge0).
by apply le_pos; smt(RealOrder.mulr_ge0 kappa_max_bnd).
qed.

local lemma count_okL (qH qS : int) &m :
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
     !(CountH.c <= qH /\ CountS.c <= qS)] = 0%r.
proof.
move=> A_count; byphoare => //; hoare; proc.
inline DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).A.forge.
call (: true); 1: by conseq />.
wp; call (A_count (<: DS2.RO1.RO) (<: DS2.RO2.RO)
                  (<: DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).O)).
by wp; call (: true); 1: by conseq />.
qed.

local lemma bad_countL &m :
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : MLDSA_RO_DS1.bad] =
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
     MLDSA_RO_DS1.bad].
proof.
byequiv (_ : ={glob A, glob MLDSA_RO_DS1} ==> ={MLDSA_RO_DS1.bad}) => //; proc.
inline{2} DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).A.forge.
call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O, glob MLDSA_RO_DS1}); 1: by sim.
wp; call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob XOFA_O, glob XOFS_O, glob MLDSA_RO_DS1,
              DS2L.EUF_CMA.sk, DS2L.EUF_CMA.qs}).
+ by proc; inline{2} 2; wp; sim.
+ by sim.
+ by proc*; inline{2} 1; wp; call (: ={glob DS2.RO1.RO}); [by sim | auto].
by wp; call (: ={glob DS2.RO1.RO, glob DS2.RO2.RO, glob MLDSA_RO_DS1}); [sim | inline *; auto].
qed.

(* Hop 1: verification additionally rejects c~ = tr *)
lemma hop1L (qH qS : int) &m : 0 <= qH => 0 <= qS =>
  (forall (H <: DS2.POracle1 {-A, -CountH, -CountS}) (G <: DS2.POracle2 {-A, -CountH, -CountS})
          (O <: DS2.SOracle {-A, -CountH, -CountS}),
     hoare [A(CountH(H), G, CountS(O)).forge :
              CountH.c = 0 /\ CountS.c = 0 ==> CountH.c <= qH /\ CountS.c <= qS]) =>
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DSL, A).main() @ &m : res] <=
  Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, A).main() @ &m : res] +
  (qH + qS * (1 + kappa_max) + 2)%r * p512.
proof.
move=> hqH hqS A_count.
have h1 := hop1L_uptobad &m.
have h2 := bad_countL &m.
have h4 := bad_okL qH qS &m hqH hqS.
have h5 := count_okL qH qS &m A_count.
have h3 : Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
             MLDSA_RO_DS1.bad] <=
          Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
             MLDSA_RO_DS1.bad /\ CountH.c <= qH /\ CountS.c <= qS] +
          Pr[DS2L.EUF_CMA(DS2.RO1.RO, DS2.RO2.RO, MLDSA_RO_DS1L, CountAL(A)).main() @ &m :
             !(CountH.c <= qH /\ CountS.c <= qS)].
+ rewrite Pr[mu_split (CountH.c <= qH /\ CountS.c <= qS)]; apply RealOrder.ler_add2l.
  by rewrite Pr[mu_sub].
have -> : (qH + qS * (1 + kappa_max) + 2)%r * p512 =
          qH%r * p512 + qS%r * ((1 + kappa_max)%r * p512) + 2%r * p512.
+ by rewrite !fromintD fromintM; ring.
smt().
qed.

end section.

end MLDSA_ROSep_Hop1L.
