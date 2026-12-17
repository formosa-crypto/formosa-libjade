require import AllCore List IntDiv.
require BitEncoding.

(* -------------------------------------------------------------------- *)
(* map                                                                  *)

lemma in_map_id ['a] (f : 'a -> 'a) (s : 'a list) :
  (forall x, x \in s => f x = x) => map f s = s.
proof. by move=> id_f; rewrite -{2}[s]map_id &(eq_in_map). qed.

lemma in_map_cancel ['a 'b] (f : 'a -> 'b) (g : 'b -> 'a) (s : 'a list) :
  (forall x, x \in s => g (f x) = x) => map g (map f s) = s.
proof. by move=> can_fg; rewrite -map_comp in_map_id. qed.

(* -------------------------------------------------------------------- *)
(* take, drop, rcons                                                    *)

lemma take_mkseqE ['a] (x0 : 'a) (s : 'a list) (i : int) : 0 <= i <= size s =>
  take i s = mkseq (fun j => nth x0 s j) i.
proof.
move=> ?; apply/eq_sym/(eq_from_nth x0).
- by rewrite size_take ~-1:/# size_mkseq /#.
rewrite size_mkseq lez_maxr 1:/# => j rgj.
by rewrite nth_mkseq //= nth_take //#.
qed.

lemma drop_mkseqE ['a] (x0 : 'a) (s : 'a list) (i : int) : 0 <= i <= size s =>
  drop i s = mkseq (fun j => nth x0 s (i + j)) (size s - i).
proof.
move=> ?; apply/eq_sym/(eq_from_nth x0).
- by rewrite size_drop ~-1:/# size_mkseq /#.
rewrite size_mkseq lez_maxr 1:/# => j rgj.
by rewrite nth_mkseq //= nth_drop //#.
qed.

(* a window inside the first list of a concatenation *)
lemma take_drop_cat ['a] (s1 s2 : 'a list) (m k : int) :
  0 <= m => 0 <= k => m + k <= size s1 => take k (drop m (s1 ++ s2)) = take k (drop m s1).
proof.
move=> hm hk hs; rewrite drop_cat.
case: (m < size s1) => h; last first.
+ have ->> : k = 0 by smt().
  by rewrite !take_le0.
rewrite take_cat size_drop //; case: (k < max 0 (size s1 - m)) => // hk'.
have -> : k - max 0 (size s1 - m) = 0 by smt().
by rewrite take0 cats0 take_oversize // size_drop //; smt().
qed.

(* rcons bs b is a prefix of p iff bs is one and b is the next element  *)
lemma take_rcons_eq ['a] (x0 : 'a) (p bs : 'a list) (b : 'a) :
  take (size (rcons bs b)) p = rcons bs b <=>
  take (size bs) p = bs /\ size bs < size p /\ nth x0 p (size bs) = b.
proof.
rewrite size_rcons; case: (size bs < size p) => hlt /=.
- rewrite (take_nth x0) 1:size_ge0 1://.
  by split => [h | [-> ->] //]; rewrite (rconssI _ _ _ _ h) (rconsIs _ _ _ _ h).
rewrite take_oversize 1:/#; apply/negP => h.
by move: hlt; rewrite h size_rcons; smt().
qed.

(* -------------------------------------------------------------------- *)
(* flatten                                                              *)

lemma flatten_map_seq1 ['a 'b] (f : 'a -> 'b) (s : 'a list) :
  flatten (map (fun x => [f x]) s) = map f s.
proof. by elim: s. qed.

lemma flatten_mkseq_seq1 ['a] (f : int -> 'a) (n : int) :
  flatten (mkseq (fun i => [f i]) n) = mkseq f n.
proof. by apply: flatten_map_seq1. qed.

lemma nth_flatten_map ['a 'b] (x0 : 'b) (f : 'a -> 'b list) (s : 'a list) (n i m : int) :
     (forall x, size (f x) = n) => 0 <= i < size s => 0 <= m < n
  => nth x0 (flatten (map f s)) (n * i + m) = nth x0 (f (nth witness s i)) m.
proof.
move=> hsz rgi rgm; rewrite (BitEncoding.BitChunking.nth_flatten x0 n).
- by apply/List.allP => x /mapP [y [_ ->]]; apply hsz.
rewrite (mulzC n) divzMDl 1:/# modzMDl pdiv_small // pmod_small //=.
by rewrite (nth_map witness).
qed.

lemma flatten_map_nil ['a 'b] (f : 'a -> 'b list) (l : 'a list) :
  (forall x, x \in l => f x = []) => flatten (map f l) = [].
proof.
elim: l => //= x l ih h; rewrite flatten_cons h // ih // => y hy.
by apply h; right.
qed.

lemma flatten_iotaS ['a] (f : int -> 'a list) (j : int) : 0 <= j =>
  flatten (map f (iota_ 0 (j + 1))) = flatten (map f (iota_ 0 j)) ++ f j.
proof.
by move=> hj; rewrite iotaSr // map_rcons flatten_rcons.
qed.

(* the indices in [m, n) contribute nothing *)
lemma flatten_range_nil ['a] (f : int -> 'a list) (a m n : int) : m <= n =>
  (forall k, m <= k < n => f k = []) =>
  flatten (map f (range a n)) = flatten (map f (range a m)).
proof.
move=> hmn hf; case: (a <= m) => ham.
- rewrite (range_cat m a n) // map_cat flatten_cat.
  by rewrite (flatten_map_nil f (range m n)) ?cats0 // => k /mem_range; apply hf.
rewrite (range_geq a m) 1:/# /= flatten_map_nil // => k /mem_range hk.
by apply hf; smt().
qed.

(* -------------------------------------------------------------------- *)
(* range, find                                                          *)

(* the index of the first i in [0, n) such that p i, None when there is none *)
op first_fail (p : int -> bool) (n : int) : int option =
  let i = find p (range 0 n) in if i < n then Some i else None.

lemma find_range_lt (p : int -> bool) (n : int) : 0 <= n =>
  (find p (range 0 n) < n) <=> exists i, 0 <= i < n /\ p i.
proof.
move=> ge0n; have := has_find p (range 0 n).
rewrite size_range (_ : max 0 (n - 0) = n) 1:/# => <-.
by rewrite hasP; split => -[i [/mem_range hi hp]]; exists i => //; rewrite mem_range.
qed.

lemma first_fail_noneP (p : int -> bool) (n : int) :
  first_fail p n = None <=> forall k, 0 <= k < n => ! p k.
proof.
rewrite /first_fail /=; case: (0 <= n) => hn; 2: smt(find_ge0).
by rewrite (find_range_lt p n hn) /#.
qed.

lemma first_fail_someP (p : int -> bool) (n i : int) :
  first_fail p n = Some i <=> (0 <= i < n /\ p i /\ forall k, 0 <= k < i => ! p k).
proof.
rewrite /first_fail /=; split.
- case: (find p (range 0 n) < n) => //= hlt <-.
  have hge := find_ge0 p (range 0 n).
  have hh : has p (range 0 n) by rewrite has_find size_range /#.
  have := nth_find 0 p (range 0 n) hh; rewrite nth_range 1:/# /= => hp.
  split; 1: smt(). split => // k hk.
  by have := before_find 0 p (range 0 n) k _; [smt() | rewrite nth_range /#].
move=> [[ge0i ltin] [hp hb]].
have -> : find p (range 0 n) = i; last by rewrite ltin.
rewrite (range_cat i) 1,2:/# find_cat.
have -> /= : ! has p (range 0 i) by rewrite hasPn => k /mem_range /hb.
by rewrite size_range range_ltn //= hp /#.
qed.

lemma first_fail_bound (p : int -> bool) (n i : int) :
  first_fail p n = Some i => 0 <= i < n.
proof. by move/first_fail_someP. qed.

lemma eq_first_fail (p q : int -> bool) (n : int) :
  (forall i, 0 <= i < n => p i = q i) => first_fail p n = first_fail q n.
proof.
by move=> h; rewrite /first_fail /= (find_eq_in p q) // => i /mem_range /h /= ->.
qed.

(* ==================================================================== *)
(* Lists of booleans                                                    *)
(* ==================================================================== *)

(* -------------------------------------------------------------------- *)
(* the number of set bits                                               *)
op ntrue (bs : bool list) = count idfun bs.

lemma ntrue_rcons bs b : ntrue (rcons bs b) = ntrue bs + b2i b.
proof. by rewrite /ntrue -cats1 count_cat; case: b. qed.

lemma ntrue0_last x0 (r : bool list) : ntrue r = 0 => r <> [] => !last x0 r.
proof.
elim: r x0 => // x r ih x0 + _; rewrite /ntrue /= => h.
have hx : !x by move: h; case: x => //=; smt(count_ge0).
case: (r = []) => [->> // | hr].
by apply ih => //; rewrite /ntrue; smt(count_ge0).
qed.

(* -------------------------------------------------------------------- *)
(* the prefix of bs up to its k-th set bit (bs when it has fewer)       *)
op pref (k : int) (bs : bool list) : bool list =
  with bs = [] => []
  with bs = b :: bs' => if k <= 0 then [] else b :: pref (k - b2i b) bs'.

lemma pref_le0 (k : int) (bs : bool list) : k <= 0 => pref k bs = [].
proof. by case: bs => //= b bs ->. qed.

lemma pref_all (k : int) (bs : bool list) : ntrue bs < k => pref k bs = bs.
proof. by elim: bs k => //= b bs ih k hk; rewrite ifF 1:#smt:(count_ge0) ih // /#. qed.

lemma pref_cat_lt (k : int) (x y : bool list) :
  ntrue x < k => pref k (x ++ y) = x ++ pref (k - ntrue x) y.
proof.
elim: x k => [|b x ih] k hk /=; 1: done.
rewrite ifF 1:#smt:(count_ge0) ih 1:/#.
by congr; congr; rewrite /b2i /idfun /=; smt().
qed.

lemma pref_cat_ge (k : int) (x y : bool list) :
  k <= ntrue x => pref k (x ++ y) = pref k x.
proof.
elim: x k => [|b x ih] k hk /=; 1: by rewrite !pref_le0.
case: (k <= 0) => // hk0; rewrite ih //.
by move: hk; rewrite /b2i /idfun /=; smt().
qed.

lemma pref_take (k : int) (y z : bool list) :
  take (size y) (pref k (y ++ z)) = pref k y.
proof.
elim: y k => [|b y ih] k /=; 1: by rewrite take0.
case: (k <= 0) => // _ /=.
by rewrite ifF 1:#smt:(size_ge0) /= ih.
qed.

lemma size_pref (k : int) (x : bool list) : size (pref k x) <= size x.
proof. by elim: x k => [|b x ih] k //=; case: (k <= 0) => _ /=; smt(size_ge0). qed.

lemma pref_prefix (k : int) (x : bool list) : pref k x = take (size (pref k x)) x.
proof.
elim: x k => [|b x ih] k //=; case: (k <= 0) => _ //=.
by rewrite ifF 1:#smt:(size_ge0) /= -ih.
qed.

lemma count_pref (k : int) (x : bool list) :
  0 <= k <= ntrue x => ntrue (pref k x) = k.
proof.
rewrite /ntrue; elim: x k => [|b x ih] k hk /=; 1: smt().
case: (k <= 0) => hk0 /=; 1: smt().
by rewrite ih; move: hk; rewrite /b2i /idfun /=; smt().
qed.

(* a read of s bits after a prefix holding at most k - s set bits lies  *)
(* in pref k                                                            *)
lemma pref_read (k : int) (S : bool list) (o s : int) :
  0 < s => ntrue (take o S) + s <= k => k <= ntrue S =>
  o + s <= size (pref k S).
proof.
elim: S k o => [|b S ih] k o hs hk hkS.
- by move: hk hkS => /=; smt().
case: (o <= 0) => ho.
- have hc := count_pref k (b :: S) _; 1: by move: hk; rewrite take_le0 //=; smt(count_ge0).
  have := count_size idfun (pref k (b :: S)).
  by move: hk; rewrite take_le0 //=; smt().
move: hk; rewrite take_cons (ifT (0 < o)) 1:/# /= => hk.
rewrite /= ifF 1:#smt:(count_ge0) /=.
by have := ih (k - b2i b) (o - 1) hs _ _; move: hkS; rewrite /b2i /idfun /=; smt().
qed.

lemma pref_size_le (k : int) (S : bool list) (m : int) :
  0 <= m => 0 <= k <= ntrue (take m S) => size (pref k S) <= m.
proof.
move=> hm hk; rewrite -(cat_take_drop m S) pref_cat_ge 1:/#.
by have := size_pref k (take m S); have := size_take_le m S hm; smt().
qed.

lemma pref_byte (k : int) (x : bool list) (lo hi : bool) : ntrue x < k =>
  pref k (x ++ [lo; hi]) = x ++ lo :: (if ntrue x + b2i lo < k then [hi] else []).
proof.
move=> hk; rewrite pref_cat_lt //= ifF 1:/# /=.
by rewrite (_ : (k - count idfun x - b2i lo <= 0) = !(count idfun x + b2i lo < k)) 1:/#; smt().
qed.

(* -------------------------------------------------------------------- *)
(* the bit list with a set bit after each run of gs (the gaps) unset    *)
(* bits                                                                 *)
op gaps2pat (gs : int list) : bool list = flatten (map (fun g => rcons (nseq g false) true) gs).

lemma gaps2pat_cons g gs : gaps2pat (g :: gs) = nseq g false ++ true :: gaps2pat gs.
proof. by rewrite /gaps2pat /= flatten_cons -cats1 -catA. qed.

lemma ntrue_gaps2pat gs : ntrue (gaps2pat gs) = size gs.
proof.
elim: gs => [|g gs ih] //=; rewrite gaps2pat_cons /ntrue count_cat count_nseq /=.
by rewrite -/(ntrue (gaps2pat gs)) ih /idfun /=; ring.
qed.

lemma last_gaps2pat gs : last true (gaps2pat gs).
proof. by elim: gs => [|g gs ih] //=; rewrite gaps2pat_cons last_cat /=. qed.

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
