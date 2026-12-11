require import AllCore IntDiv List Distr DInterval DList Xreal StdBigop.
from Jasmin require import JWord.
from JazzEC require import Array256.

require import DistrExtra JWordExtra Leakage.
from Spec require import Parameters GFq Rq.
from Spec require MLDSA.
require Geometric.

abstract theory MLDSA_ExpandS.

clone MLDSA.MLDSAT as Spec.
import Spec.
import Round ZModQ Zq MLDSAParams Bigreal.

lemma eta_cases : Eta = 2 \/ Eta = 4 by smt(param_sets).

(* -------------------------------------------------------------------- *)
(* RejBoundedPoly's loop as a transformer of its state (j, a): a        *)
(* half-byte appends a coefficient when accepted and 0 <= j < 256, a    *)
(* byte processes its low half-byte, then its high half-byte            *)
type rbp_state = int * poly.

op rbp_nib (st : rbp_state) (n : int) : rbp_state =
  if 0 <= st.`1 < 256 then
    match CoeffFromHalfByte n with
    | None => st
    | Some c => (st.`1 + 1, st.`2.[st.`1 <- incoeff c])
    end
  else st.

(* (generic in the state, which the leakage below extends) *)
op byte_of ['st] (nib : 'st -> int -> 'st) (st : 'st) (b : W8.t) : 'st =
  nib (nib st (to_uint b %% 16)) (to_uint b %/ 16).

op rbp_byte : rbp_state -> W8.t -> rbp_state = byte_of rbp_nib.

(* a uniform byte is a pair of uniform half-bytes, low half first *)
op of_nibs (p : int * int) : W8.t = W8.of_int (p.`1 + 16 * p.`2).

lemma dword_nibs : W8.dword = dmap ([0..15] `*` [0..15]) of_nibs.
proof.
apply eq_funi_ll; [exact W8.dword_funi | exact W8.dword_ll | | ].
- apply is_full_funiform.
  + move=> w; apply/supp_dmap; exists (to_uint w %% 16, to_uint w %/ 16).
    rewrite supp_dprod !supp_dinter /of_nibs /=.
    have [h0 h1] := W8.to_uint_cmp w; rewrite (: W8.modulus = 256) // in h1.
    by split; [smt() | rewrite addzC mulzC -divz_eq W8.to_uintK].
  apply dmap_uni_in_inj; 2: by apply dprod_uni; apply dinter_uni.
  move=> [l1 h1] [l2 h2]; rewrite !supp_dprod !supp_dinter /of_nibs /= => r1 r2.
  move/(congr1 W8.to_uint); rewrite !W8.of_uintK !modz_small; 1,2: smt().
  smt().
by apply dmap_ll; apply dprod_ll; split; apply dinter_ll.
qed.

(* -------------------------------------------------------------------- *)
(* a potential on the state that is preserved, in expectation, by a     *)
(* uniform half-byte is preserved by a uniform byte, and by a list of   *)
(* uniform bytes                                                        *)
op nib_mart_of ['st] (nib : 'st -> int -> 'st) (F : 'st -> xreal) =
  forall st, Ep [0..15] (fun n => F (nib st n)) = F st.

abbrev nib_mart = nib_mart_of rbp_nib.

lemma byte_of_nibs ['st] (nib : 'st -> int -> 'st) st lo hi :
  0 <= lo <= 15 => 0 <= hi <= 15 =>
  byte_of nib st (of_nibs (lo, hi)) = nib (nib st lo) hi.
proof.
move=> hlo hhi; rewrite /byte_of /of_nibs /= (modz_small (lo + 16 * hi)) 1:/#.
by rewrite mulzC modzMDr divzMDr // modz_small 1:/# divz_small 1:/#.
qed.

lemma byte_mart_of ['st] (nib : 'st -> int -> 'st) F : nib_mart_of nib F =>
  forall st, Ep W8.dword (fun b => F (byte_of nib st b)) = F st.
proof.
move=> hF st; rewrite dword_nibs Ep_dmap dprod_dlet Ep_dlet -hF.
apply eq_Ep => lo /supp_dinter hlo /=; rewrite Ep_dlet -hF.
apply eq_Ep => hi /supp_dinter hhi /=.
by rewrite Ep_dunit /= byte_of_nibs.
qed.

lemma block_mart_of ['st] (nib : 'st -> int -> 'st) F : nib_mart_of nib F =>
  forall k st, 0 <= k =>
  Ep (dlist W8.dword k) (fun l => F (foldl (byte_of nib) st l)) = F st.
proof.
move=> hF; elim/natind => [k le0k st ge0k|k ge0k ih st _].
- by rewrite (_ : k = 0) 1:/# dlist0 // Ep_dunit.
rewrite dlistS //= Ep_dmap dprod_dlet Ep_dlet -(byte_mart_of nib F hF st).
apply eq_Ep => b _ /=; rewrite Ep_dlet -(ih (byte_of nib st b) ge0k).
by apply eq_Ep => l _ /=; rewrite Ep_dunit.
qed.

lemma block_mart F : nib_mart F =>
  forall k st, 0 <= k => Ep (dlist W8.dword k) (fun l => F (foldl rbp_byte st l)) = F st.
proof. exact (block_mart_of rbp_nib). qed.

(* -------------------------------------------------------------------- *)
(* the half-bytes accepted by CoeffFromHalfByte hit every coefficient   *)
(* of [-Eta..Eta] equally often: 3 times for Eta = 2, once for Eta = 4  *)
op nib_mult = if Eta = 2 then 3 else 1.

hint simplify in rangered : range_geq, range_ltn, BRA.big_consT, BRA.big_nil.

lemma nib_sum (h : int option -> real) :
  BRA.bigi predT (fun n => h (CoeffFromHalfByte n)) 0 16
  = (16 - nib_mult * (2 * Eta + 1))%r * h None
    + nib_mult%r * BRA.bigi predT (fun c => h (Some c)) (-Eta) (Eta + 1).
proof.
by rewrite /nib_mult /CoeffFromHalfByte; case: eta_cases => ->; simplify hint +rangered; ring.
qed.

lemma sum_b2r ['a] (P : 'a -> bool) s : BRA.big predT (fun x => b2r (P x)) s = (count P s)%r.
proof.
elim: s => [|x s ih] /=; 1: by rewrite BRA.big_nil.
rewrite BRA.big_consT /= ih fromintD.
by case: (P x) => _ /=; rewrite ?b2i1 ?b2i0.
qed.

(* -------------------------------------------------------------------- *)
(* the potential of the event [res = t]: the coefficients produced so   *)
(* far agree with t, times the probability of drawing the remaining     *)
(* coefficients of t                                                    *)
op dcoeff : coeff distr = dmap [-Eta..Eta] incoeff.

lemma mu1_dcoeff x : mu1 dcoeff x
  = BRA.bigi predT (fun c => b2r (incoeff c = x)) (-Eta) (Eta + 1) / (2 * Eta + 1)%r.
proof.
rewrite dmap1E dinterE size_filter /(\o) /pred1 sum_b2r.
by have := gt0_eta; smt().
qed.

op agree (t : poly) (st : rbp_state) = forall i, 0 <= i < st.`1 => st.`2.[i] = t.[i].

op rbp_tail (t : poly) (j : int) = BRM.bigi predT (fun i => mu1 dcoeff t.[i]) j 256.

op rbp_pot (t : poly) (st : rbp_state) = b2r (agree t st) * rbp_tail t st.`1.

lemma agree_set t j (a : poly) x : 0 <= j < 256 =>
  agree t (j + 1, a.[j <- x]) <=> agree t (j, a) /\ x = t.[j].
proof.
move=> hj; rewrite /agree /=; split => [h | [h ->] i hi].
- split => [i hi|]; 1: by rewrite -h 1:/# get_setE /#.
  by rewrite -(h j) 1:/# get_setE /#.
by rewrite get_setE //; case: (i = j) => [-> // | hij]; rewrite h /#.
qed.

lemma rbp_tailS t j : j < 256 => rbp_tail t j = mu1 dcoeff t.[j] * rbp_tail t (j + 1).
proof. by move=> hj; rewrite /rbp_tail BRM.big_ltn. qed.

(* the potential is a martingale for a uniform half-byte *)
lemma rbp_pot_nib t st :
  BRA.bigi predT (fun n => rbp_pot t (rbp_nib st n)) 0 16 = 16%r * rbp_pot t st.
proof.
case: st => j a; case: (0 <= j < 256) => hj; last by rewrite /rbp_nib /= hj /= sumri_const.
pose h := oapp (fun c => b2r (agree t (j, a)) * b2r (incoeff c = t.[j]) * rbp_tail t (j + 1))
               (rbp_pot t (j, a)).
have -> : (fun n => rbp_pot t (rbp_nib (j, a) n)) = (fun n => h (CoeffFromHalfByte n)).
- apply fun_ext => n; rewrite /rbp_nib /= hj /h /=; case: (CoeffFromHalfByte n) => //= c.
  by rewrite /rbp_pot /= agree_set //; smt().
rewrite nib_sum /h /= /rbp_pot /= rbp_tailS 1:/# mu1_dcoeff.
rewrite -BRA.mulr_suml -BRA.mulr_sumr.
have : (2 * Eta + 1)%r <> 0%r by smt(gt0_eta).
rewrite fromintB fromintM; move: ((2 * Eta + 1)%r) => d hd.
by field.
qed.

lemma nib_mart_real_of ['st] (nib : 'st -> int -> 'st) (f : 'st -> real) :
  (forall st, 0%r <= f st) =>
  (forall st, BRA.bigi predT (fun n => f (nib st n)) 0 16 = 16%r * f st) =>
  nib_mart_of nib (fun st => (f st)%xr).
proof.
move=> ge0f hf st /=; rewrite Ep_dinterval /= bigiXR 1:/# hf.
rewrite smulrp -of_realI -of_realM //; 1,2: smt().
by have -> : inv 16%r * (16%r * f st) = f st by field.
qed.

lemma rbp_tail_rng t j : 0%r <= rbp_tail t j <= 1%r.
proof.
split; 1: by apply prodr_ge0 => i _ /=; apply ge0_mu.
have <- := BRM.big1_eq predT<:int> (range j 256).
by move=> _; apply ler_prod => i _ /=; rewrite ge0_mu le1_mu.
qed.

lemma rbp_pot_rng t st : 0%r <= rbp_pot t st <= 1%r.
proof. by rewrite /rbp_pot; have := rbp_tail_rng t st.`1; case: (agree t st). qed.

(* the potentials of [res = t] and of [res <> t] *)
lemma pot_mart t : nib_mart (fun st => (rbp_pot t st)%xr).
proof.
by apply (nib_mart_real_of rbp_nib); [move=> st; have := rbp_pot_rng t st | apply rbp_pot_nib].
qed.

lemma copot_mart t : nib_mart (fun st => (1%r - rbp_pot t st)%xr).
proof.
apply (nib_mart_real_of rbp_nib) => st /=; 1: by have := rbp_pot_rng t st; smt().
by rewrite -BRA.sumrB sumri_const // rbp_pot_nib; ring.
qed.

lemma foldl_rbp_done l (a : poly) : foldl rbp_byte (256, a) l = (256, a).
proof. by elim: l => //= b l; rewrite {1}/rbp_byte /byte_of /rbp_nib. qed.

(* -------------------------------------------------------------------- *)
(* the XOF on fresh randomness: a block of 64 uniform bytes is drawn    *)
(* whenever the position enters a new block                             *)
module XOFS_F : XOF_RejBPoly = {
  var pos : int
  var buf : W8.t list

  proc init(rho : Bytes66.t) : unit = {
    pos <- 0;
  }

  proc next() : W8.t = {
    var b;
    if (pos %% 64 = 0) {
      buf <$ dlist W8.dword 64;
    }
    b <- nth witness buf (pos %% 64);
    pos <- pos + 1;
    return b;
  }
}.

(* the bytes of the current block that are still to be read *)
op rest (pos : int) (buf : W8.t list) = if pos %% 64 = 0 then [] else drop (pos %% 64) buf.

lemma rest_next pos (buf : W8.t list) : size buf = 64 =>
  nth witness buf (pos %% 64) :: rest (pos + 1) buf = drop (pos %% 64) buf.
proof.
move=> hsz; rewrite (drop_nth witness) 1:/# /rest.
case: ((pos + 1) %% 64 = 0) => h.
- have -> : pos %% 64 = 63 by move: h; rewrite -modzDml; smt(modz_ge0 ltz_pmod).
  by rewrite drop_oversize 1:/#.
by move: h; rewrite -modzDml; smt(modz_ge0 ltz_pmod).
qed.

lemma foldl_rest ['st] (f : 'st -> W8.t -> 'st) st pos (buf : W8.t list) : size buf = 64 =>
  foldl f (f st (nth witness buf (pos %% 64))) (rest (pos + 1) buf)
  = foldl f st (drop (pos %% 64) buf).
proof. by move=> hsz; rewrite -rest_next. qed.

op rbp_inv (j pos : int) (buf : W8.t list) =
  0 <= j <= 256 /\ (pos %% 64 <> 0 => size buf = 64).

(* over the fresh XOF, a martingale potential, applied to the state     *)
(* reached once the bytes left in the current block are processed,      *)
(* bounds the expectation of its value on the result                    *)
lemma RejBoundedPoly_fresh_e (F : rbp_state -> xreal) : nib_mart F =>
  ehoare [RejBoundedPoly(XOFS_F).sample : F (0, witness) ==> F (256, res)].
proof.
move=> hF; proc.
while (rbp_inv j XOFS_F.pos XOFS_F.buf `|`
       F (foldl rbp_byte (j, a) (rest XOFS_F.pos XOFS_F.buf))).
- move=> &hr; case: (j{hr} < 256) => hj; 1: by rewrite /(`|`) xlexoo.
  apply xle_cxr_r => _; apply xle_cxr_r => -[hj' _].
  by rewrite (_ : j{hr} = 256) 1:/# foldl_rbp_done.
- (* reading the byte: a fresh block keeps the potential by block_mart *)
  seq 1 : ((0 <= j < 256 /\ (XOFS_F.pos %% 64 <> 0 => size XOFS_F.buf = 64)) `|`
           F (foldl rbp_byte (rbp_byte (j, a) z) (rest XOFS_F.pos XOFS_F.buf))).
  + inline XOFS_F.next; wp; skip => &hr.
    apply xle_cxr_r => hj; apply xle_cxr_r => -[hj0 hsz].
    case: (XOFS_F.pos{hr} %% 64 = 0) => hp /=.
    * rewrite {2}/rest hp /= -(block_mart F hF 64 (j{hr}, a{hr})) //.
      apply le_Ep => l; rewrite supp_dlist // => -[hl _]; apply xle_cxr_l; 1: smt().
      by have := foldl_rest rbp_byte (j{hr}, a{hr}) XOFS_F.pos{hr} l hl; rewrite hp drop0 /= => ->.
    apply xle_cxr_l; 1: smt().
    by rewrite foldl_rest 1:hsz // /rest hp.
  (* processing the byte: the two half-bytes, as in rbp_byte *)
  wp; skip => &hr; apply xle_cxr_r => -[hj hsz] /=.
  have -> : rbp_byte (j{hr}, a{hr}) z{hr}
    = rbp_nib (rbp_nib (j{hr}, a{hr}) (to_uint z{hr} %% 16)) (to_uint z{hr} %/ 16) by done.
  rewrite /rbp_nib /= hj /=.
  case: (CoeffFromHalfByte (to_uint z{hr} %% 16)) => [|c0] /=.
  + case: (CoeffFromHalfByte (to_uint z{hr} %/ 16)) => [|c1] /=.
    * by apply xle_cxr_l => //; rewrite /rbp_inv; smt().
    rewrite hj /= (_ : j{hr} < 256) 1:/# /=.
    by apply xle_cxr_l => //; rewrite /rbp_inv; smt().
  rewrite (_ : 0 <= j{hr} + 1) 1:/# /=.
  case: (CoeffFromHalfByte (to_uint z{hr} %/ 16)) => [|c1] /=;
    by case: (j{hr} + 1 < 256) => h /=; apply xle_cxr_l => //; rewrite /rbp_inv; smt().
inline XOFS_F.init; wp; skip => &hr.
by apply xle_cxr_l; rewrite /rbp_inv /rest.
qed.

lemma mu1_dpoly t : mu1 (dpoly (-Eta) Eta) t = rbp_tail t 0.
proof.
rewrite /dpoly /Array256E.darray -/dcoeff dmap1E /(\o) /pred1.
rewrite (mu_eq_support _ _ (pred1 (Array256.to_list t))).
- move=> l; rewrite supp_dlist // => -[hl _] /=; rewrite /pred1.
  by rewrite eq_iff; split => [<- | ->]; [rewrite of_listK | rewrite to_listK].
rewrite dlist1E // size_to_list /= /rbp_tail.
by rewrite /to_list /mkseq BRM.big_mapT /(\o).
qed.

lemma rbp_pot0 t (a : poly) : rbp_pot t (0, a) = mu1 (dpoly (-Eta) Eta) t.
proof. by rewrite /rbp_pot /agree mu1_dpoly /= /#. qed.

lemma rbp_pot256 t (a : poly) : rbp_pot t (256, a) = b2r (a = t).
proof.
rewrite /rbp_pot /rbp_tail BRM.big_geq //= /agree /=.
by congr; rewrite eq_iff; split => [h | -> //]; apply Array256.ext_eq.
qed.

lemma RejBoundedPoly_fresh_le t &m rho :
  Pr[RejBoundedPoly(XOFS_F).sample(rho) @ &m : res = t] <= mu1 (dpoly (-Eta) Eta) t.
proof.
byehoare (: (mu1 (dpoly (-Eta) Eta) t)%xr ==> (res = t)%xr) => //.
conseq (RejBoundedPoly_fresh_e (fun st => (rbp_pot t st)%xr) (pot_mart t)).
- move=> _; apply xle_cxr_l => [r | ]; 1: by rewrite /= rbp_pot256.
  by rewrite rbp_pot0.
by move=> &hr; apply xle_cxr_r => _; rewrite rbp_pot256.
qed.

lemma RejBoundedPoly_fresh_neq t &m rho :
  Pr[RejBoundedPoly(XOFS_F).sample(rho) @ &m : res <> t] <= 1%r - mu1 (dpoly (-Eta) Eta) t.
proof.
byehoare (: (1%r - mu1 (dpoly (-Eta) Eta) t)%xr ==> (res <> t)%xr) => //.
- conseq (RejBoundedPoly_fresh_e (fun st => (1%r - rbp_pot t st)%xr) (copot_mart t)).
  + move=> _; apply xle_cxr_l => [r | ]; 1: by rewrite /= rbp_pot256; case: (r = t).
    by rewrite rbp_pot0.
  by move=> &hr; apply xle_cxr_r => _; rewrite rbp_pot256; case: (res{hr} = t).
by have := le1_mu (dpoly (-Eta) Eta) (pred1 t); smt().
qed.

(* -------------------------------------------------------------------- *)
(* RejBoundedPoly terminates over the fresh XOF: a read inside a block  *)
(* moves forward in it, and the first byte of a fresh block is zero,    *)
(* hence an accepted half-byte, with probability 1/256                  *)
lemma coeff_nib0 : CoeffFromHalfByte 0 <> None.
proof. by rewrite /CoeffFromHalfByte; case: eta_cases => ->. qed.

op rbf_variant (j pos : int) =
  (256 - j) * 65 + (if pos %% 64 = 0 then 0 else 64 - pos %% 64).

lemma RejBoundedPoly_fresh_ll : islossless RejBoundedPoly(XOFS_F).sample.
proof.
have next_ll : islossless XOFS_F.next.
- proc; wp; if => //; auto => />.
  by move=> _ _; apply/dlist_ll/W8.dword_ll.
proc; inline XOFS_F.init; sp.
conseq (_ : 0 <= j <= 256 ==> _) => //.
while (0 <= j <= 256) (rbf_variant j XOFS_F.pos) (256 * 65 + 64) (1%r / 256%r).
- by [].
- by [].
- by move=> _ pos j0 hj; rewrite /rbf_variant; smt(modz_ge0 ltz_pmod).
- move=> hw; seq 5 : (0 <= j <= 256).
  + by wp; call (: true); auto.
  + by wp; call next_ll; auto => /> /#.
  + by apply hw.
  + by hoare; wp; call (: true); auto => /> /#.
  by [].
- by wp; call next_ll; auto => /> /#.
split; 1: smt().
move=> v; inline XOFS_F.next; case (XOFS_F.pos %% 64 = 0).
- rcondt 1; 1: by auto.
  wp; rnd (fun l => nth witness l 0 = W8.zero); skip => &hr /=.
  move=> [[hj [hj' <-]] hp]; split.
  + rewrite (mu_dlist_head W8.dword 64 witness (pred1 W8.zero) W8.dword_ll) //.
    by rewrite DW8.mu1_dword.
  move=> _ l _ h0; rewrite hp h0 /= coeff_nib0 /= /rbf_variant hp /=.
  by rewrite -modzDml hp /=; smt().
conseq (_ : _ ==> _ : = 1%r) => //; 1: by move=> &hr; smt().
rcondf 1; 1: by auto.
wp; skip => &hr [[hj [hj' <-]] hp] /=; rewrite /rbf_variant hp /=.
have : (if (XOFS_F.pos{hr} + 1) %% 64 = 0 then 0 else 64 - (XOFS_F.pos{hr} + 1) %% 64)
         < 64 - XOFS_F.pos{hr} %% 64.
- by rewrite -modzDml; smt(modz_ge0 ltz_pmod).
by move: (if _ then _ else _) => d hd; smt().
qed.

lemma RejBoundedPoly_fresh_pr t &m rho :
  Pr[RejBoundedPoly(XOFS_F).sample(rho) @ &m : res = t] = mu1 (dpoly (-Eta) Eta) t.
proof.
have hll : Pr[RejBoundedPoly(XOFS_F).sample(rho) @ &m : true] = 1%r.
- by byphoare RejBoundedPoly_fresh_ll.
move: hll; rewrite Pr [mu_split (res = t)] /=.
have := RejBoundedPoly_fresh_le t &m rho.
by have := RejBoundedPoly_fresh_neq t &m rho; smt().
qed.

(* -------------------------------------------------------------------- *)
(* over the fresh XOF, RejBoundedPoly samples dpoly (-Eta) Eta          *)
module SampleBP = {
  proc sample() : poly = {
    var a;
    a <$ dpoly (-Eta) Eta;
    return a;
  }
}.

equiv RejBoundedPoly_fresh : RejBoundedPoly(XOFS_F).sample ~ SampleBP.sample : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a; rewrite RejBoundedPoly_fresh_pr.
by byphoare => //; proc; rnd; auto.
qed.

(* -------------------------------------------------------------------- *)
(* over the fresh XOF, ExpandS samples s1 and s2 coefficient-wise       *)
import PolyLVec PolyKVec.

clone DList.Program as PS with
  type t <- poly,
  op   d <- dpoly (-Eta) Eta.

module SampleS = {
  proc l() : polylvec = {
    var s;
    s <$ dpolyl (dpoly (-Eta) Eta);
    return s;
  }

  proc k() : polykvec = {
    var s;
    s <$ dpolyk (dpoly (-Eta) Eta);
    return s;
  }

  proc sample() : polylvec * polykvec = {
    var s1, s2;
    s1 <@ l();
    s2 <@ k();
    return (s1, s2);
  }
}.

(* ExpandS with each polynomial sampled directly *)
module ExpandS_D = {
  proc l() : polylvec = {
    var r, si;
    var s : polylvec;
    s <- witness;
    r <- 0;
    while (r < lvec) {
      si <@ SampleBP.sample();
      s <- s.[r <- si];
      r <- r + 1;
    }
    return s;
  }

  proc k() : polykvec = {
    var r, si;
    var s : polykvec;
    s <- witness;
    r <- 0;
    while (r < kvec) {
      si <@ SampleBP.sample();
      s <- s.[r <- si];
      r <- r + 1;
    }
    return s;
  }

  proc sample() : polylvec * polykvec = {
    var s1, s2;
    s1 <@ l();
    s2 <@ k();
    return (s1, s2);
  }
}.

equiv ExpandS_fresh_D : ExpandS(XOFS_F).sample ~ ExpandS_D.sample : true ==> ={res}.
proof.
proc; inline ExpandS_D.l ExpandS_D.k; wp.
while (r{1} = r0{2} /\ s2{1} = s0{2}); 1: by wp; call RejBoundedPoly_fresh; auto.
wp; while (r{1} = r{2} /\ s1{1} = s{2}); 1: by wp; call RejBoundedPoly_fresh; auto.
by auto.
qed.

equiv l_snoc : ExpandS_D.l ~ PS.LoopSnoc.sample :
  n{2} = lvec ==> res{1} = LArray.of_list witness res{2}.
proof.
proc; inline SampleBP.sample; wp.
while (r{1} = i{2} /\ n{2} = lvec /\ size l{2} = r{1} /\ 0 <= r{1} <= lvec /\
       forall k, 0 <= k < r{1} => s{1}.[k] = nth witness l{2} k).
- auto => /> &1 &2 h0 h1 hk hl x _; rewrite size_cat /=; split; 1: smt().
  by move=> k hk0 hk1; rewrite LArray.get_setE 1:/# nth_cat; smt().
auto => />; split; 1: smt(gt0_l).
move=> s l h1 h2 h3 h4 hk; apply LArray.ext_eq => k hk'.
by rewrite LArray.get_of_list //; smt().
qed.

equiv k_snoc : ExpandS_D.k ~ PS.LoopSnoc.sample :
  n{2} = kvec ==> res{1} = KArray.of_list witness res{2}.
proof.
proc; inline SampleBP.sample; wp.
while (r{1} = i{2} /\ n{2} = kvec /\ size l{2} = r{1} /\ 0 <= r{1} <= kvec /\
       forall k, 0 <= k < r{1} => s{1}.[k] = nth witness l{2} k).
- auto => /> &1 &2 h0 h1 hk hl x _; rewrite size_cat /=; split; 1: smt().
  by move=> k hk0 hk1; rewrite KArray.get_setE 1:/# nth_cat; smt().
auto => />; split; 1: smt(gt0_k).
move=> s l h1 h2 h3 h4 hk; apply KArray.ext_eq => k hk'.
by rewrite KArray.get_of_list //; smt().
qed.

equiv l_dist : ExpandS_D.l ~ SampleS.l : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a.
have -> : Pr[ExpandS_D.l() @ &1 : res = a]
          = Pr[PS.Sample.sample(lvec) @ &1 : LArray.of_list witness res = a].
- byequiv (_ : n{2} = lvec ==> res{1} = LArray.of_list witness res{2}) => //.
  transitivity PS.LoopSnoc.sample
    (n{2} = lvec ==> res{1} = LArray.of_list witness res{2}) (={n} ==> ={res}) => //.
  + by move=> _ &m ->; exists lvec.
  + by apply l_snoc.
  by symmetry; conseq PS.Sample_LoopSnoc_eq.
have -> : Pr[PS.Sample.sample(lvec) @ &1 : LArray.of_list witness res = a]
          = mu (dlist (dpoly (-Eta) Eta) lvec) (fun l => LArray.of_list witness l = a).
- by byphoare (: n = lvec ==> LArray.of_list witness res = a) => //; proc; rnd; auto.
have -> : Pr[SampleS.l() @ &2 : res = a] = mu1 (dpolyl (dpoly (-Eta) Eta)) a.
- by byphoare => //; proc; rnd; auto.
by rewrite /dpolyl dmap1E /pred1 /(\o).
qed.

equiv k_dist : ExpandS_D.k ~ SampleS.k : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a.
have -> : Pr[ExpandS_D.k() @ &1 : res = a]
          = Pr[PS.Sample.sample(kvec) @ &1 : KArray.of_list witness res = a].
- byequiv (_ : n{2} = kvec ==> res{1} = KArray.of_list witness res{2}) => //.
  transitivity PS.LoopSnoc.sample
    (n{2} = kvec ==> res{1} = KArray.of_list witness res{2}) (={n} ==> ={res}) => //.
  + by move=> _ &m ->; exists kvec.
  + by apply k_snoc.
  by symmetry; conseq PS.Sample_LoopSnoc_eq.
have -> : Pr[PS.Sample.sample(kvec) @ &1 : KArray.of_list witness res = a]
          = mu (dlist (dpoly (-Eta) Eta) kvec) (fun l => KArray.of_list witness l = a).
- by byphoare (: n = kvec ==> KArray.of_list witness res = a) => //; proc; rnd; auto.
have -> : Pr[SampleS.k() @ &2 : res = a] = mu1 (dpolyk (dpoly (-Eta) Eta)) a.
- by byphoare => //; proc; rnd; auto.
by rewrite /dpolyk dmap1E /pred1 /(\o).
qed.

equiv ExpandS_fresh : ExpandS(XOFS_F).sample ~ SampleS.sample : true ==> ={res}.
proof.
transitivity ExpandS_D.sample (true ==> ={res}) (true ==> ={res}) => //.
- exact ExpandS_fresh_D.
by proc; call k_dist; call l_dist.
qed.

(* -------------------------------------------------------------------- *)
(* The leakage of RejBoundedPoly (RejBoundedPolyL, spec/Sampling.ec) is *)
(* the acceptance bit of every half-byte it reads. Over the fresh XOF,  *)
(* the bits are independent of the polynomial: each half-byte is        *)
(* accepted with probability nacc / 16 and, given the bits, the         *)
(* coefficients are uniform                                             *)

(* the number of accepted half-bytes: 15 for Eta = 2, 9 for Eta = 4 *)
op nacc = nib_mult * (2 * Eta + 1).

lemma nacc_rng : 0 < nacc < 16.
proof. by rewrite /nacc /nib_mult; case: eta_cases => ->. qed.

op accepted (n : int) = CoeffFromHalfByte n <> None.

(* the acceptance bit of a uniform half-byte *)
op daccept : bool distr = dmap [0..15] accepted.

lemma daccept_ll : is_lossless daccept.
proof. by apply/dmap_ll/dinter_ll. qed.

(* the weight of a bit *)
op wbit (b : bool) = (if b then nacc%r else (16 - nacc)%r) / 16%r.

lemma accepted_sum (h : bool -> real) :
  BRA.bigi predT (fun n => h (accepted n)) 0 16
  = (16 - nacc)%r * h false + nacc%r * h true.
proof.
rewrite (nib_sum (fun o => h (o <> None))) /= sumri_const; 1: smt(gt0_eta).
by rewrite /nacc fromintM; ring.
qed.

lemma mu1_daccept b : mu1 daccept b = wbit b.
proof.
rewrite dmap1E dinterE size_filter /= -sum_b2r -/(BRA.bigi _ _ 0 16).
by rewrite (accepted_sum (fun x => b2r (pred1 b x))) /wbit /pred1; case: b.
qed.

(* -------------------------------------------------------------------- *)
(* the acceptance pattern: bits drawn from daccept until 256 of them    *)
(* are set, which is the stopping rule of RejBoundedPolyL               *)
op ntrue (bs : bool list) = count idfun bs.

lemma ntrue_rcons bs b : ntrue (rcons bs b) = ntrue bs + b2i b.
proof. by rewrite /ntrue -cats1 count_cat; case: b. qed.

module SamplePat = {
  proc sample() : bool list = {
    var b, bs;
    bs <- [];
    while (ntrue bs < 256) {
      b <$ daccept;
      bs <- rcons bs b;
    }
    return bs;
  }
}.

(* the patterns produced: 256 bits set, the last one set *)
op pat_valid (p : bool list) = ntrue p = 256 /\ last false p.

(* the potential of the event [res = p]: the bits drawn so far are a    *)
(* prefix of p, times the probability of drawing the remaining bits     *)
op pat_pot (p bs : bool list) =
  b2r (pat_valid p /\ take (size bs) p = bs) *
  BRM.bigi predT (fun i => wbit (nth false p i)) (size bs) (size p).

lemma take_rcons_eq (p bs : bool list) b :
  take (size (rcons bs b)) p = rcons bs b <=>
  take (size bs) p = bs /\ size bs < size p /\ nth false p (size bs) = b.
proof.
rewrite size_rcons; case: (size bs < size p) => hlt /=.
- rewrite (take_nth false) 1:size_ge0 1://.
  by split => [h | [-> ->] //]; rewrite (rconssI _ _ _ _ h) (rconsIs _ _ _ _ h).
rewrite take_oversize 1:/#; apply/negP => h.
by move: hlt; rewrite h size_rcons; smt().
qed.

lemma ntrue0_last x0 (r : bool list) : ntrue r = 0 => r <> [] => !last x0 r.
proof.
elim: r x0 => // x r ih x0 + _; rewrite /ntrue /= => h.
have hx : !x by move: h; case: x => //=; smt(count_ge0).
case: (r = []) => [->> // | hr].
by apply ih => //; rewrite /ntrue; smt(count_ge0).
qed.

(* a prefix of a valid pattern with 256 bits set is the pattern *)
lemma pat_end p bs :
  pat_valid p => take (size bs) p = bs => 256 <= ntrue bs => bs = p.
proof.
move=> [hn hl] ht hbs; have := cat_take_drop (size bs) p; rewrite ht.
move: (drop (size bs) p) => r hp.
have hr : ntrue r = 0.
- by move: hn; rewrite -hp /ntrue count_cat; smt(count_ge0).
case: (r = []) => [->> | hne]; 1: by rewrite -hp cats0.
by move: hl; rewrite -hp last_cat; have := ntrue0_last (last false bs) r hr hne.
qed.

lemma pat_pot_end p bs : pat_valid bs => pat_pot p bs = b2r (bs = p).
proof.
move=> hv; rewrite /pat_pot; case: (bs = p) => [<<- | hne].
- by rewrite hv take_size BRM.big_geq.
suff -> : !(pat_valid p /\ take (size bs) p = bs) by done.
by apply/negP => -[hp ht]; apply hne; apply (pat_end p bs hp ht); smt().
qed.

(* the potential is a martingale for a bit drawn by daccept *)
lemma pat_pot_bit p bs : ntrue bs < 256 =>
  (16 - nacc)%r * pat_pot p (rcons bs false) + nacc%r * pat_pot p (rcons bs true)
  = 16%r * pat_pot p bs.
proof.
move=> hbs; rewrite /pat_pot !take_rcons_eq !size_rcons.
case: (pat_valid p /\ take (size bs) p = bs) => [[hv ht] | h] /=; last by smt().
have hlt : size bs < size p.
- rewrite ltzNge; apply/negP => hge; move: hbs; rewrite -ht take_oversize //.
  by move: hv => [-> _].
rewrite hv ht hlt /= (BRM.big_ltn (size bs)) 1:// /=.
by case: (nth false p (size bs)) => _ /=; rewrite /wbit /=; field.
qed.

lemma wbit_rng b : 0%r <= wbit b <= 1%r.
proof. by rewrite /wbit; have := nacc_rng; case: b => _ /=; smt(). qed.

lemma pat_pot_rng p bs : 0%r <= pat_pot p bs <= 1%r.
proof.
rewrite /pat_pot; case: (pat_valid p /\ take (size bs) p = bs) => _ /=; 1: split.
- by apply prodr_ge0 => i _ /=; have := wbit_rng (nth false p i).
- move=> _; have <- := BRM.big1_eq predT<:int> (range (size bs) (size p)).
  by apply ler_prod => i _ /=; have := wbit_rng (nth false p i).
done.
qed.

lemma pat_mart_real (f : bool list -> real) :
  (forall bs, 0%r <= f bs) =>
  (forall bs, ntrue bs < 256 =>
     (16 - nacc)%r * f (rcons bs false) + nacc%r * f (rcons bs true) = 16%r * f bs) =>
  forall bs, ntrue bs < 256 => Ep daccept (fun b => (f (rcons bs b))%xr) = (f bs)%xr.
proof.
move=> ge0f hf bs hbs; rewrite Ep_dmap Ep_dinterval /= bigiXR 1:/#.
have := accepted_sum (fun b => f (rcons bs b)); move=> /= ->; rewrite (hf bs hbs).
rewrite -of_realI -of_realM //; 1,2: smt().
by have -> : inv 16%r * (16%r * f bs) = f bs by field.
qed.

(* SamplePat preserves a martingale potential in expectation *)
lemma SamplePat_e (F : bool list -> xreal) :
  (forall bs, ntrue bs < 256 => Ep daccept (fun b => F (rcons bs b)) = F bs) =>
  ehoare [SamplePat.sample : F [] ==> pat_valid res `|` F res].
proof.
move=> hF; proc.
while ((ntrue bs <= 256 /\ (ntrue bs = 256 => last false bs)) `|` F bs).
- move=> &hr; apply xle_cxr_r => hn; apply xle_cxr_r => -[h1 h2].
  by apply xle_cxr_l => //; rewrite /pat_valid; smt().
- wp; skip => &hr; apply xle_cxr_r => hlt; apply xle_cxr_r => -[h1 h2].
  rewrite -(hF bs{hr} hlt); apply le_Ep => b _ /=.
  by apply xle_cxr_l => //; rewrite ntrue_rcons last_rcons; case: b => /=; smt().
by wp; skip => &hr; apply xle_cxr_l.
qed.

lemma pat_mart p :
  forall bs, ntrue bs < 256 =>
  Ep daccept (fun b => (pat_pot p (rcons bs b))%xr) = (pat_pot p bs)%xr.
proof.
apply (pat_mart_real (pat_pot p)); 1: by move=> bs; have := pat_pot_rng p bs.
exact pat_pot_bit.
qed.

lemma copat_mart p :
  forall bs, ntrue bs < 256 =>
  Ep daccept (fun b => (1%r - pat_pot p (rcons bs b))%xr) = (1%r - pat_pot p bs)%xr.
proof.
apply (pat_mart_real (fun bs => 1%r - pat_pot p bs)) => bs /=.
- by have := pat_pot_rng p bs; smt().
move=> hbs; have -> : 16%r * (1%r - pat_pot p bs) = 16%r - 16%r * pat_pot p bs by ring.
by rewrite -(pat_pot_bit p bs hbs) fromintB; ring.
qed.

(* SamplePat terminates: a bit is set with probability nacc / 16 > 0 *)
lemma SamplePat_ll : islossless SamplePat.sample.
proof.
proc; sp; conseq (_ : true ==> _) => //.
while true (256 - ntrue bs) 256 (wbit true) => //.
- by move=> _ bs _; rewrite /ntrue; smt(count_ge0).
- move=> hw; seq 2 : true.
  + by auto.
  + by auto => /> _ _; exact daccept_ll.
  + exact hw.
  + by hoare; auto.
  by [].
- by auto => /> _ _; exact daccept_ll.
split; 1: by move=> _; have := nacc_rng; rewrite /wbit; smt().
move=> z; wp; rnd (fun b => b); skip => &hr /> _; split.
- by rewrite -mu1_daccept; apply mu_le => b _ ->.
by move=> _ v _ _; rewrite ntrue_rcons b2i1; smt().
qed.

lemma SamplePat_pr p &m : Pr[SamplePat.sample() @ &m : res = p] = pat_pot p [].
proof.
have hle : Pr[SamplePat.sample() @ &m : res = p] <= pat_pot p [].
- byehoare (: (pat_pot p [])%xr ==> (res = p)%xr) => //.
  + conseq (SamplePat_e (fun bs => (pat_pot p bs)%xr) (pat_mart p)).
    * move=> &hr; apply xle_cxr_l => // r; apply xle_cxr_r => hv /=.
      by rewrite pat_pot_end //; case: (r = p).
    move=> &hr; apply xle_cxr_r => _; apply xle_cxr_r => hv /=.
    by rewrite pat_pot_end //; case: (res{hr} = p).
  by have := pat_pot_rng p [].
have hneq : Pr[SamplePat.sample() @ &m : res <> p] <= 1%r - pat_pot p [].
- byehoare (: (1%r - pat_pot p [])%xr ==> (res <> p)%xr) => //.
  + conseq (SamplePat_e (fun bs => (1%r - pat_pot p bs)%xr) (copat_mart p)).
    * move=> &hr; apply xle_cxr_l => // r; apply xle_cxr_r => hv /=.
      by rewrite pat_pot_end //; case: (r = p).
    move=> &hr; apply xle_cxr_r => _; apply xle_cxr_r => hv /=.
    by rewrite pat_pot_end //; case: (res{hr} = p).
  by have := pat_pot_rng p []; smt().
have hll : Pr[SamplePat.sample() @ &m : true] = 1%r by byphoare SamplePat_ll.
by move: hll; rewrite Pr [mu_split (res = p)] /=; smt().
qed.

(* i.e. a valid pattern p has probability prod_i wbit p_i *)
lemma pat_pot0 p :
  pat_pot p [] = b2r (pat_valid p) * BRM.bigi predT (fun i => wbit (nth false p i)) 0 (size p).
proof. by rewrite /pat_pot take0. qed.

(* -------------------------------------------------------------------- *)
(* SamplePat as a distribution: a pattern is given by its 256 gaps, the *)
(* numbers of rejected half-bytes before each accepted one, which are   *)
(* independent and geometric                                            *)
op gaps2pat (gs : int list) : bool list = flatten (map (fun g => rcons (nseq g false) true) gs).

op dgap : int distr = Geometric.geometric_failure (wbit true).

op dpat : bool list distr = dmap (dlist dgap 256) gaps2pat.

lemma wbitF : wbit false = 1%r - wbit true.
proof. by rewrite /wbit /=; field. qed.

lemma dpat_ll : is_lossless dpat.
proof.
apply/dmap_ll/dlist_ll/Geometric.geometric_failure_ll.
by rewrite /wbit /=; have := nacc_rng; smt().
qed.

lemma mu1_dgap g : mu1 dgap g = if 0 <= g then wbit true * wbit false ^ g else 0%r.
proof.
rewrite /dgap Geometric.geometric_failure1E /= wbitF.
by rewrite (_ : DBool.Biased.clamp (wbit true) = wbit true) //; have := wbit_rng true; smt(DBool.Biased.clamp_id).
qed.

lemma supp_dgap g : g \in dgap => 0 <= g.
proof. by rewrite /support mu1_dgap; case: (0 <= g). qed.

lemma gaps2pat_cons g gs : gaps2pat (g :: gs) = nseq g false ++ true :: gaps2pat gs.
proof. by rewrite /gaps2pat /= flatten_cons -cats1 -catA. qed.

lemma ntrue_gaps2pat gs : ntrue (gaps2pat gs) = size gs.
proof.
elim: gs => [|g gs ih] //=; rewrite gaps2pat_cons /ntrue count_cat count_nseq /=.
by rewrite -/(ntrue (gaps2pat gs)) ih /idfun /=; ring.
qed.

lemma last_gaps2pat gs : last true (gaps2pat gs).
proof. by elim: gs => [|g gs ih] //=; rewrite gaps2pat_cons last_cat /=. qed.

lemma valid_gaps2pat gs : size gs = 256 => pat_valid (gaps2pat gs).
proof.
move=> hs; rewrite /pat_valid ntrue_gaps2pat hs /=.
by case: gs hs => [// | g gs _]; rewrite gaps2pat_cons last_cat /= last_gaps2pat.
qed.

lemma gaps2pat_inj gs1 gs2 : all (fun g => 0 <= g) gs1 => all (fun g => 0 <= g) gs2 =>
  gaps2pat gs1 = gaps2pat gs2 => gs1 = gs2.
proof.
elim: gs1 gs2 => [|g1 gs1 ih] [|g2 gs2] //=; rewrite ?gaps2pat_cons.
- by move=> _; rewrite /gaps2pat /= flatten_nil; case: (nseq g2 false).
- by move=> _; rewrite /gaps2pat /= flatten_nil; case: (nseq g1 false).
move=> [h1 a1] [h2 a2] heq.
have := congr1 (find idfun) _ _ heq; rewrite !find_cat !has_nseq /idfun /= !size_nseq.
move=> hm; have hg : g1 = g2 by smt().
by move: heq; rewrite hg => /catsI /= heq; apply ih.
qed.

lemma pat2gaps p : (p = [] \/ last false p) =>
  exists gs, all (fun g => 0 <= g) gs /\ gaps2pat gs = p.
proof.
elim: p => [_ | b p ih h]; 1: by exists [].
case: (p = []) => [->> | hp].
- by move: h => /= ->; exists [0]; rewrite gaps2pat_cons nseq0 /gaps2pat flatten_nil.
have [gs [ha hg]] : exists gs, all (fun g => 0 <= g) gs /\ gaps2pat gs = p.
- by apply ih; right; move: h => /=; case: p hp ih => //= b0 p0 _ _.
case: b h => _.
- by exists (0 :: gs); rewrite gaps2pat_cons nseq0 hg /=.
move: ha hg; case: gs => [|g gs] /=.
- by move=> hg; move: hp; rewrite -hg /gaps2pat flatten_nil.
move=> [hg0 ha] hg; exists ((g + 1) :: gs).
by rewrite /= gaps2pat_cons nseqS 1:/# /= -hg gaps2pat_cons; smt().
qed.

lemma prod_nseq_false g : 0 <= g => BRM.big predT wbit (nseq g false) = wbit false ^ g.
proof.
elim: g => [|g hg ih]; 1: by rewrite nseq0 BRM.big_nil RField.expr0.
by rewrite nseqS // BRM.big_consT ih RField.exprS.
qed.

lemma prod_gaps2pat gs : all (fun g => 0 <= g) gs =>
  BRM.big predT wbit (gaps2pat gs) = BRM.big predT (fun g => wbit true * wbit false ^ g) gs.
proof.
elim: gs => [|g gs ih] /=; 1: by rewrite BRM.big_nil.
move=> [hg ha]; rewrite gaps2pat_cons BRM.big_cat BRM.big_consT BRM.big_consT ih //.
by rewrite prod_nseq_false //=; ring.
qed.

lemma mu1_dpat p : mu1 dpat p = pat_pot p [].
proof.
rewrite pat_pot0 dmap1E /(\o) /pred1.
case: (pat_valid p) => hv /=; last first.
- rewrite (mu_eq_support _ _ pred0) 2:mu0 // => gs; rewrite supp_dlist // => -[hs _].
  by rewrite /pred0 /= eq_iff; split => // heq; apply hv; rewrite -heq valid_gaps2pat.
have [gs [hge hg]] := pat2gaps p _; 1: by right; move: hv => [_ ->].
have hsz : size gs = 256 by rewrite -ntrue_gaps2pat hg; move: hv => [-> _].
rewrite (mu_eq_support _ _ (pred1 gs)).
- move=> gs0; rewrite supp_dlist // => -[hs0 ha0] /=; rewrite /pred1 -hg eq_iff.
  split => [heq | -> //]; apply (gaps2pat_inj gs0 gs) => //.
  by apply/List.allP => g hg0; apply supp_dgap; move/List.allP: ha0; apply.
rewrite dlist1E // hsz /=.
have -> : BRM.bigi predT (fun i => wbit (nth false p i)) 0 (size p) = BRM.big predT wbit p.
- by rewrite (BRM.big_nth false predT wbit p).
rewrite -hg prod_gaps2pat //; apply BRM.eq_big_seq => g hg0 /=.
by rewrite mu1_dgap; move/List.allP: hge => /(_ g hg0) /= ->.
qed.

module SampleDPat = {
  proc sample() : bool list = {
    var bs;
    bs <$ dpat;
    return bs;
  }
}.

equiv SamplePat_dpat : SamplePat.sample ~ SampleDPat.sample : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 p; rewrite SamplePat_pr -mu1_dpat.
by byphoare => //; proc; rnd; skip.
qed.

(* -------------------------------------------------------------------- *)
(* RejBoundedPolyL returning the bits themselves                        *)
module RejBoundedPolyB(XOF : XOF_RejBPoly) = {
  proc sample(rho : Bytes66.t) : poly * bool list = {
    var j, z, z0, z1, bs;
    var a : poly;
    a <- witness;
    bs <- [];
    XOF.init(rho);
    j <- 0;
    while (j < 256) {
      z <@ XOF.next();
      z0 <- CoeffFromHalfByte (to_uint z %% 16);
      z1 <- CoeffFromHalfByte (to_uint z %/ 16);
      bs <- rcons bs (z0 <> None);
      if (z0 <> None) { a.[j] <- incoeff (oget z0); j <- j + 1; }
      if (j < 256) { bs <- rcons bs (z1 <> None); }
      if ((z1 <> None) && (j < 256)) { a.[j] <- incoeff (oget z1); j <- j + 1; }
    }
    return (a, bs);
  }
}.

equiv RejBoundedPolyL_B (XOF <: XOF_RejBPoly) :
  RejBoundedPolyL(XOF).sample ~ RejBoundedPolyB(XOF).sample :
  ={rho, glob XOF} ==> res{1} = (res{2}.`1, accept_leak res{2}.`2) /\ ={glob XOF}.
proof.
proc; while (={j, a, bs, glob XOF}); 1: by wp; call (: true); auto.
by wp; call (: true); auto.
qed.

equiv RejBoundedPolyB_eq (XOF <: XOF_RejBPoly) :
  RejBoundedPolyB(XOF).sample ~ RejBoundedPoly(XOF).sample :
  ={rho, glob XOF} ==> res{1}.`1 = res{2} /\ ={glob XOF}.
proof.
proc; while (={j, a, glob XOF}); 1: by wp; call (: true); auto.
by wp; call (: true); auto.
qed.

(* the state of RejBoundedPolyB's loop: the polynomial and the bits,    *)
(* the number of coefficients produced is the number of bits set        *)
type rbpl_state = poly * bool list.

op rbpl_nib (st : rbpl_state) (n : int) : rbpl_state =
  if ntrue st.`2 < 256 then
    match CoeffFromHalfByte n with
    | None => (st.`1, rcons st.`2 false)
    | Some c => (st.`1.[ntrue st.`2 <- incoeff c], rcons st.`2 true)
    end
  else st.

op rbpl_byte : rbpl_state -> W8.t -> rbpl_state = byte_of rbpl_nib.

lemma ntrue_ge0 bs : 0 <= ntrue bs.
proof. exact count_ge0. qed.

lemma foldl_rbpl_done l (st : rbpl_state) : 256 <= ntrue st.`2 => foldl rbpl_byte st l = st.
proof.
move=> h; have hn : !(ntrue st.`2 < 256) by smt().
have hb : forall b, rbpl_byte st b = st.
- by move=> b; rewrite /rbpl_byte /byte_of /rbpl_nib hn /= hn.
by elim: l => //= b l; rewrite hb.
qed.

op rbpl_inv (j : int) (bs : bool list) (pos : int) (buf : W8.t list) =
  j = ntrue bs /\ j <= 256 /\ (j = 256 => last false bs) /\ (pos %% 64 <> 0 => size buf = 64).

(* over the fresh XOF, a martingale potential on the extended state     *)
(* bounds the expectation of its value on the result, which is a valid  *)
(* pattern                                                              *)
lemma RejBoundedPolyB_fresh_e (F : rbpl_state -> xreal) : nib_mart_of rbpl_nib F =>
  ehoare [RejBoundedPolyB(XOFS_F).sample : F (witness, []) ==> pat_valid res.`2 `|` F res].
proof.
move=> hF; proc.
while (rbpl_inv j bs XOFS_F.pos XOFS_F.buf `|`
       F (foldl rbpl_byte (a, bs) (rest XOFS_F.pos XOFS_F.buf))).
- move=> &hr; apply xle_cxr_r => hj; apply xle_cxr_r => -[hj1 [hj2 [hl _]]].
  rewrite foldl_rbpl_done /=; 1: smt().
  by apply xle_cxr_l => //; rewrite /pat_valid; smt().
- seq 1 : ((j < 256 /\ j = ntrue bs /\ (XOFS_F.pos %% 64 <> 0 => size XOFS_F.buf = 64)) `|`
           F (foldl rbpl_byte (rbpl_byte (a, bs) z) (rest XOFS_F.pos XOFS_F.buf))).
  + inline XOFS_F.next; wp; skip => &hr.
    apply xle_cxr_r => hj; apply xle_cxr_r => -[hj0 [_ [_ hsz]]].
    case: (XOFS_F.pos{hr} %% 64 = 0) => hp /=.
    * rewrite {2}/rest hp /= -(block_mart_of rbpl_nib F hF 64 (a{hr}, bs{hr})) //.
      apply le_Ep => l; rewrite supp_dlist // => -[hl _]; apply xle_cxr_l; 1: smt().
      have := foldl_rest rbpl_byte (a{hr}, bs{hr}) XOFS_F.pos{hr} l hl.
      by rewrite hp drop0 /= => ->; rewrite /rbpl_byte.
    apply xle_cxr_l; 1: smt().
    by rewrite foldl_rest 1:hsz // /rest hp.
  (* processing the byte: the two half-bytes, as in rbpl_byte *)
  wp; skip => &hr; apply xle_cxr_r => -[hj [hjb hsz]] /=.
  have -> : rbpl_byte (a{hr}, bs{hr}) z{hr}
    = rbpl_nib (rbpl_nib (a{hr}, bs{hr}) (to_uint z{hr} %% 16)) (to_uint z{hr} %/ 16) by done.
  rewrite /rbpl_nib /= -hjb hj /=.
  move: (CoeffFromHalfByte (to_uint z{hr} %% 16)) (CoeffFromHalfByte (to_uint z{hr} %/ 16)).
  move=> o0 o1; case: o0 => /= [|c0].
  + rewrite ntrue_rcons b2i0 /= -hjb hj /=.
    by case: o1 => /= [|c1]; apply xle_cxr_l => //;
      rewrite /rbpl_inv !ntrue_rcons ?last_rcons ?b2i0 ?b2i1 /=; smt().
  rewrite ntrue_rcons b2i1 -hjb; case: (j{hr} + 1 < 256) => h1 /=.
  + by case: o1 => /= [|c1]; apply xle_cxr_l => //;
      rewrite /rbpl_inv !ntrue_rcons ?last_rcons ?b2i0 ?b2i1 /=; smt().
  by apply xle_cxr_l => //;
      rewrite /rbpl_inv !ntrue_rcons ?last_rcons ?b2i0 ?b2i1 /=; smt().
inline XOFS_F.init; wp; skip => &hr.
by apply xle_cxr_l; rewrite /rbpl_inv /rest.
qed.

(* the potential of the event [res = (t, p)]: the product of rbp_pot   *)
(* and of pat_pot, since an accepted half-byte appends a uniform        *)
(* coefficient                                                          *)
op rbpl_pot (t : poly) (p : bool list) (st : rbpl_state) =
  rbp_pot t (ntrue st.`2, st.`1) * pat_pot p st.`2.

lemma rbp_pot_coeffs t j (a : poly) : 0 <= j < 256 =>
  BRA.bigi predT (fun c => rbp_pot t (j + 1, a.[j <- incoeff c])) (-Eta) (Eta + 1)
  = (2 * Eta + 1)%r * rbp_pot t (j, a).
proof.
move=> hj; have := rbp_pot_nib t (j, a).
have -> : (fun n => rbp_pot t (rbp_nib (j, a) n))
  = (fun n => oapp (fun c => rbp_pot t (j + 1, a.[j <- incoeff c])) (rbp_pot t (j, a))
                   (CoeffFromHalfByte n)).
- by apply fun_ext => n; rewrite /rbp_nib /= hj /=; case: (CoeffFromHalfByte n).
rewrite (nib_sum (oapp (fun c => rbp_pot t (j + 1, a.[j <- incoeff c])) (rbp_pot t (j, a)))).
by rewrite /= /nib_mult; case: eta_cases => -> /=; smt().
qed.

lemma rbpl_pot_nib t p st :
  BRA.bigi predT (fun n => rbpl_pot t p (rbpl_nib st n)) 0 16 = 16%r * rbpl_pot t p st.
proof.
case: st => a bs; case: (ntrue bs < 256) => hj; last by rewrite /rbpl_nib /= hj /= sumri_const.
pose h := fun (o : int option) =>
  match o with
  | None => rbp_pot t (ntrue bs, a) * pat_pot p (rcons bs false)
  | Some c => rbp_pot t (ntrue bs + 1, a.[ntrue bs <- incoeff c]) * pat_pot p (rcons bs true)
  end.
have -> : (fun n => rbpl_pot t p (rbpl_nib (a, bs) n)) = (fun n => h (CoeffFromHalfByte n)).
- apply fun_ext => n; rewrite /rbpl_nib /= hj /h /rbpl_pot /=.
  by case: (CoeffFromHalfByte n) => /= [|c]; rewrite ntrue_rcons.
rewrite nib_sum /h /= -BRA.mulr_suml rbp_pot_coeffs; 1: smt(ntrue_ge0).
rewrite /rbpl_pot /=.
have -> : 16%r * (rbp_pot t (ntrue bs, a) * pat_pot p bs)
          = rbp_pot t (ntrue bs, a) * (16%r * pat_pot p bs) by ring.
by rewrite -(pat_pot_bit p bs hj) /nacc; ring.
qed.

lemma rbpl_pot_rng t p st : 0%r <= rbpl_pot t p st <= 1%r.
proof.
rewrite /rbpl_pot; have := rbp_pot_rng t (ntrue st.`2, st.`1).
have := pat_pot_rng p st.`2; move: (rbp_pot _ _) (pat_pot _ _) => x y.
by move=> [hy0 hy1] [hx0 hx1]; split; [smt() | move=> _; smt()].
qed.

lemma rbpl_mart t p : nib_mart_of rbpl_nib (fun st => (rbpl_pot t p st)%xr).
proof.
apply (nib_mart_real_of rbpl_nib); 2: by apply rbpl_pot_nib.
by move=> st; have := rbpl_pot_rng t p st.
qed.

lemma corbpl_mart t p : nib_mart_of rbpl_nib (fun st => (1%r - rbpl_pot t p st)%xr).
proof.
apply (nib_mart_real_of rbpl_nib) => st /=; 1: by have := rbpl_pot_rng t p st; smt().
by rewrite -BRA.sumrB sumri_const // rbpl_pot_nib; ring.
qed.

lemma rbpl_pot0 t p :
  rbpl_pot t p (witness, []) = mu1 (dpoly (-Eta) Eta) t * pat_pot p [].
proof. by rewrite /rbpl_pot /= /ntrue /= rbp_pot0. qed.

lemma rbpl_pot_end t p (st : rbpl_state) :
  pat_valid st.`2 => rbpl_pot t p st = b2r (st = (t, p)).
proof.
case: st => a bs hv; rewrite /rbpl_pot /= pat_pot_end //.
rewrite (_ : ntrue bs = 256); 1: by move: hv => [-> _].
by rewrite rbp_pot256; case: (a = t); case: (bs = p).
qed.

lemma RejBoundedPolyB_fresh_pr t p &m rho :
  Pr[RejBoundedPolyB(XOFS_F).sample(rho) @ &m : res = (t, p)]
  = mu1 (dpoly (-Eta) Eta) t * pat_pot p [].
proof.
have hle : Pr[RejBoundedPolyB(XOFS_F).sample(rho) @ &m : res = (t, p)]
           <= mu1 (dpoly (-Eta) Eta) t * pat_pot p [].
- byehoare (: (mu1 (dpoly (-Eta) Eta) t * pat_pot p [])%xr ==> (res = (t, p))%xr) => //.
  + conseq (RejBoundedPolyB_fresh_e (fun st => (rbpl_pot t p st)%xr) (rbpl_mart t p)).
    * move=> &hr; apply xle_cxr_l => [r | ]; 2: by rewrite rbpl_pot0.
      by apply xle_cxr_r => hv /=; rewrite rbpl_pot_end //; case: (r = (t, p)).
    move=> &hr; apply xle_cxr_r => _; apply xle_cxr_r => hv /=.
    by rewrite rbpl_pot_end //; case: (res{hr} = (t, p)).
  by have := rbpl_pot_rng t p (witness, []); rewrite rbpl_pot0.
have hneq : Pr[RejBoundedPolyB(XOFS_F).sample(rho) @ &m : res <> (t, p)]
            <= 1%r - mu1 (dpoly (-Eta) Eta) t * pat_pot p [].
- byehoare (: (1%r - mu1 (dpoly (-Eta) Eta) t * pat_pot p [])%xr ==> (res <> (t, p))%xr) => //.
  + conseq (RejBoundedPolyB_fresh_e (fun st => (1%r - rbpl_pot t p st)%xr) (corbpl_mart t p)).
    * move=> &hr; apply xle_cxr_l => [r | ]; 2: by rewrite rbpl_pot0.
      by apply xle_cxr_r => hv /=; rewrite rbpl_pot_end //; case: (r = (t, p)).
    move=> &hr; apply xle_cxr_r => _; apply xle_cxr_r => hv /=.
    by rewrite rbpl_pot_end //; case: (res{hr} = (t, p)).
  by have := rbpl_pot_rng t p (witness, []); rewrite rbpl_pot0; smt().
have hll : Pr[RejBoundedPolyB(XOFS_F).sample(rho) @ &m : true] = 1%r.
- have -> : Pr[RejBoundedPolyB(XOFS_F).sample(rho) @ &m : true]
            = Pr[RejBoundedPoly(XOFS_F).sample(rho) @ &m : true].
  + by byequiv (RejBoundedPolyB_eq XOFS_F).
  by byphoare RejBoundedPoly_fresh_ll.
by move: hll; rewrite Pr [mu_split (res = (t, p))] /=; smt().
qed.

(* -------------------------------------------------------------------- *)
(* over the fresh XOF, RejBoundedPolyL samples the polynomial from      *)
(* dpoly (-Eta) Eta and, independently, the pattern from SamplePat      *)
module SampleBPB = {
  proc sample() : poly * bool list = {
    var a, bs;
    a <$ dpoly (-Eta) Eta;
    bs <@ SamplePat.sample();
    return (a, bs);
  }
}.

module SampleBPL = {
  proc sample() : poly * leakage = {
    var a, bs;
    a <$ dpoly (-Eta) Eta;
    bs <@ SamplePat.sample();
    return (a, accept_leak bs);
  }
}.

lemma SampleBPB_pr t p &m :
  Pr[SampleBPB.sample() @ &m : res = (t, p)] = mu1 (dpoly (-Eta) Eta) t * pat_pot p [].
proof.
byphoare (: true ==> res = (t, p)) => //; proc.
seq 1 : (a = t) (mu1 (dpoly (-Eta) Eta) t) (pat_pot p []) _ 0%r => //.
- by rnd; skip.
- call (: true ==> res = p); 2: by skip => /> /#.
  bypr => &m0; split; 1: by have := pat_pot_rng p [].
  by move=> _; apply (SamplePat_pr p &m0).
by hoare; call (_: true); auto => /#.
qed.

equiv RejBoundedPolyB_fresh : RejBoundedPolyB(XOFS_F).sample ~ SampleBPB.sample :
  true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 [t p].
by rewrite RejBoundedPolyB_fresh_pr SampleBPB_pr.
qed.

equiv RejBoundedPolyL_fresh : RejBoundedPolyL(XOFS_F).sample ~ SampleBPL.sample :
  true ==> ={res}.
proof.
transitivity RejBoundedPolyB(XOFS_F).sample
  (={rho, glob XOFS_F} ==> res{1} = (res{2}.`1, accept_leak res{2}.`2))
  (true ==> res{2} = (res{1}.`1, accept_leak res{1}.`2)) => //.
- by move=> &1 &2 _; exists XOFS_F.buf{1} XOFS_F.pos{1} rho{1}.
- by conseq (RejBoundedPolyL_B XOFS_F).
transitivity SampleBPB.sample (true ==> ={res})
  (true ==> res{2} = (res{1}.`1, accept_leak res{1}.`2)) => //.
- exact RejBoundedPolyB_fresh.
by proc; call (_: true); [sim | auto].
qed.

(* -------------------------------------------------------------------- *)
(* over the fresh XOF, the leakage of ExpandSL is independent of s1 and *)
(* s2: it is the leakage of lvec + kvec independent patterns            *)
module SampleSL = {
  proc pats(npat : int) : leakage = {
    var i, bs;
    var sl : leakage;
    sl <- Empty;
    i <- 0;
    while (i < npat) {
      bs <@ SamplePat.sample();
      sl <- lcat sl (accept_leak bs);
      i <- i + 1;
    }
    return sl;
  }

  proc sample() : (polylvec * polykvec) * leakage = {
    var s, sl;
    s <@ SampleS.sample();
    sl <@ pats(lvec + kvec);
    return (s, sl);
  }
}.

(* ExpandSL with each polynomial and its pattern sampled directly *)
module ExpandSL_I = {
  proc sample() : (polylvec * polykvec) * leakage = {
    var si, r, l;
    var s1 : polylvec;
    var s2 : polykvec;
    var sl : leakage;
    s1 <- witness;
    s2 <- witness;
    sl <- Empty;
    r <- 0;
    while (r < lvec) {
      (si, l) <@ SampleBPL.sample();
      s1 <- s1.[r <- si];
      sl <- lcat sl l;
      r <- r + 1;
    }
    r <- 0;
    while (r < kvec) {
      (si, l) <@ SampleBPL.sample();
      s2 <- s2.[r <- si];
      sl <- lcat sl l;
      r <- r + 1;
    }
    return ((s1, s2), sl);
  }
}.

(* the same, SampleBPL inlined, with a counter per loop *)
module ExpandSL_J = {
  proc sample() : (polylvec * polykvec) * leakage = {
    var si, r1, r2, bs;
    var s1 : polylvec;
    var s2 : polykvec;
    var sl : leakage;
    s1 <- witness;
    s2 <- witness;
    sl <- Empty;
    r1 <- 0;
    while (r1 < lvec) {
      si <$ dpoly (-Eta) Eta;
      s1 <- s1.[r1 <- si];
      bs <@ SamplePat.sample();
      sl <- lcat sl (accept_leak bs);
      r1 <- r1 + 1;
    }
    r2 <- 0;
    while (r2 < kvec) {
      si <$ dpoly (-Eta) Eta;
      s2 <- s2.[r2 <- si];
      bs <@ SamplePat.sample();
      sl <- lcat sl (accept_leak bs);
      r2 <- r2 + 1;
    }
    return ((s1, s2), sl);
  }
}.

(* the polynomials first, then the patterns *)
module ExpandSL_D = {
  proc sample() : (polylvec * polykvec) * leakage = {
    var s1, s2, sl;
    s1 <@ ExpandS_D.l();
    s2 <@ ExpandS_D.k();
    sl <@ SampleSL.pats(lvec + kvec);
    return ((s1, s2), sl);
  }
}.

equiv ExpandSL_fresh_I : ExpandSL(XOFS_F).sample ~ ExpandSL_I.sample : true ==> ={res}.
proof.
proc; while (={r, s1, s2, sl}); 1: by wp; call RejBoundedPolyL_fresh; auto.
wp; while (={r, s1, s2, sl}); 1: by wp; call RejBoundedPolyL_fresh; auto.
by auto.
qed.

equiv ExpandSL_I_J : ExpandSL_I.sample ~ ExpandSL_J.sample : true ==> ={res}.
proof.
proc; inline SampleBPL.sample.
while (r{1} = r2{2} /\ ={s1, s2, sl}).
- by swap{2} 2 1; wp; call (_: true); [sim | rnd; auto].
wp; while (r{1} = r1{2} /\ ={s1, s2, sl}).
- by swap{2} 2 1; wp; call (_: true); [sim | rnd; auto].
by auto.
qed.

equiv ExpandSL_J_D : ExpandSL_J.sample ~ ExpandSL_D.sample : true ==> ={res}.
proof.
(* split each loop into its polynomial part and its pattern part, then  *)
(* move the patterns of s1 after the polynomials of s2                  *)
proc; fission{1} 5!1 @ 2, 4; fission{1} 9!1 @ 2, 4; swap{1} [6..7] 2.
seq 5 1 : (={s1} /\ s2{1} = witness /\ sl{1} = Empty).
- inline{2} ExpandS_D.l SampleBP.sample.
  by wp; while (r1{1} = r{2} /\ s1{1} = s{2}); auto.
seq 2 1 : (={s1, s2} /\ sl{1} = Empty).
- inline{2} ExpandS_D.k SampleBP.sample.
  by wp; while (r2{1} = r{2} /\ s2{1} = s{2}); auto.
inline{2} SampleSL.pats; splitwhile{2} 4 : (i < lvec).
wp; while (r2{1} + lvec = i{2} /\ npat{2} = lvec + kvec /\ sl{1} = sl0{2}).
- by wp; call (_: true); [sim | auto => /#].
wp; while (r1{1} = i{2} /\ npat{2} = lvec + kvec /\ sl{1} = sl0{2} /\ r1{1} <= lvec).
- by wp; call (_: true); [sim | auto => />; smt(gt0_k)].
by auto => />; smt(gt0_l gt0_k).
qed.

equiv ExpandSL_D_S : ExpandSL_D.sample ~ SampleSL.sample : true ==> ={res}.
proof.
proc; inline SampleS.sample; wp.
call (_: true); 1: by sim.
by wp; call k_dist; call l_dist.
qed.

equiv ExpandSL_fresh : ExpandSL(XOFS_F).sample ~ SampleSL.sample : true ==> ={res}.
proof.
transitivity ExpandSL_I.sample (true ==> ={res}) (true ==> ={res}) => //.
- exact ExpandSL_fresh_I.
transitivity ExpandSL_J.sample (true ==> ={res}) (true ==> ={res}) => //.
- exact ExpandSL_I_J.
transitivity ExpandSL_D.sample (true ==> ={res}) (true ==> ={res}) => //.
- exact ExpandSL_J_D.
exact ExpandSL_D_S.
qed.

(* the leakage of lvec + kvec independent patterns, as a distribution *)
op dkpat : leakage distr =
  dmap (dlist dpat (lvec + kvec)) (fun ps => flatten (map accept_leak ps)).

lemma dkpat_ll : is_lossless dkpat.
proof. by apply/dmap_ll/dlist_ll/dpat_ll. qed.

module SampleKPat = {
  proc sample() : leakage = {
    var sl;
    sl <$ dkpat;
    return sl;
  }
}.

clone DList.Program as PPat with
  type t <- bool list,
  op   d <- dpat.

module PatsD = {
  proc pats(npat : int) : leakage = {
    var i, bs;
    var sl : leakage;
    sl <- Empty;
    i <- 0;
    while (i < npat) {
      bs <@ SampleDPat.sample();
      sl <- lcat sl (accept_leak bs);
      i <- i + 1;
    }
    return sl;
  }
}.

equiv pats_dkpat : SampleSL.pats ~ SampleKPat.sample : npat{1} = lvec + kvec ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a hn.
have -> : Pr[SampleSL.pats(npat{1}) @ &1 : res = a]
          = Pr[PPat.Sample.sample(lvec + kvec) @ &1 : flatten (map accept_leak res) = a].
- byequiv (_ : npat{1} = n{2} ==> res{1} = flatten (map accept_leak res{2})) => //.
  transitivity PatsD.pats (={npat} ==> ={res})
    (npat{1} = n{2} ==> res{1} = flatten (map accept_leak res{2})) => //.
  + by move=> &m1 &m2 h; exists arg{m1}.
  + by proc; while (={i, npat, sl}); [wp; call SamplePat_dpat | ]; auto.
  transitivity PPat.LoopSnoc.sample
    (npat{1} = n{2} ==> res{1} = flatten (map accept_leak res{2})) (={n} ==> ={res}) => //.
  + by move=> &m1 &m2 h; exists arg{m2}.
  + proc; inline SampleDPat.sample.
    while (i{1} = i{2} /\ npat{1} = n{2} /\ sl{1} = flatten (map accept_leak l{2})).
    * by auto => /> &m2 _ x _; rewrite map_cat flatten_cat /= flatten_seq1.
    by auto.
  by symmetry; conseq PPat.Sample_LoopSnoc_eq.
have -> : Pr[PPat.Sample.sample(lvec + kvec) @ &1 : flatten (map accept_leak res) = a]
          = mu (dlist dpat (lvec + kvec)) (fun l => flatten (map accept_leak l) = a).
- by byphoare (: n = lvec + kvec ==> flatten (map accept_leak res) = a) => //; proc; rnd; auto.
have -> : Pr[SampleKPat.sample() @ &2 : res = a] = mu1 dkpat a.
- by byphoare => //; proc; rnd; auto.
by rewrite /dkpat dmap1E /pred1 /(\o).
qed.

(* -------------------------------------------------------------------- *)
(* the seeds of the polynomials of s1 and s2 are pairwise distinct      *)
op sseed (rho : Bytes64.t) (r : int) : Bytes66.t =
  Bytes66.of_list (Bytes64.to_list rho ++ IntegerToBytes r 2).

lemma sseed_inj rho r1 r2 : 0 <= r1 < 65536 => 0 <= r2 < 65536 =>
  Bytes66.to_list (sseed rho r1) = Bytes66.to_list (sseed rho r2) => r1 = r2.
proof.
move=> h1 h2; rewrite /sseed !Bytes66.of_listK.
- by rewrite size_cat Bytes64.size_to_list size_IntegerToBytes.
- by rewrite size_cat Bytes64.size_to_list size_IntegerToBytes.
rewrite eqseq_cat // => -[_ h].
by rewrite -(IntegerToBytesK r1 2) // h IntegerToBytesK.
qed.

end MLDSA_ExpandS.
