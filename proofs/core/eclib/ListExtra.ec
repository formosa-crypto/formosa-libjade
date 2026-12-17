require import AllCore List IntDiv.
require BitEncoding.

(* move to list theory *)
lemma in_map_id ['a] (f : 'a -> 'a) (s : 'a list) :
  (forall x, x \in s => f x = x) => map f s = s.
proof. by move=> id_f; rewrite -{2}[s]map_id &(eq_in_map). qed.

lemma in_map_cancel ['a 'b] (f : 'a -> 'b) (g : 'b -> 'a) (s : 'a list) :
  (forall x, x \in s => g (f x) = x) => map g (map f s) = s.
proof. by move=> can_fg; rewrite -map_comp in_map_id. qed.

lemma flatten_map_seq1 ['a 'b] (f : 'a -> 'b) (s : 'a list) :
  flatten (map (fun x => [f x]) s) = map f s.
proof. by elim: s. qed.

lemma flatten_mkseq_seq1 ['a] (f : int -> 'a) (n : int) :
  flatten (mkseq (fun i => [f i]) n) = mkseq f n.
proof. by apply: flatten_map_seq1. qed.
(* *)

(* -------------------------------------------------------------------- *)
lemma take_mkseqE ['a] (x0 : 'a) (s : 'a list) (i : int) : 0 <= i <= size s =>
  take i s = mkseq (fun j => nth x0 s j) i.
proof.
move=> ?; apply/eq_sym/(eq_from_nth x0).
- by rewrite size_take ~-1:/# size_mkseq /#.
rewrite size_mkseq lez_maxr 1:/# => j rgj.
by rewrite nth_mkseq //= nth_take //#.
qed.

(* -------------------------------------------------------------------- *)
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

lemma nth_flatten_map ['a 'b] (x0 : 'b) (f : 'a -> 'b list) (s : 'a list) (n i m : int) :
     (forall x, size (f x) = n) => 0 <= i < size s => 0 <= m < n
  => nth x0 (flatten (map f s)) (n * i + m) = nth x0 (f (nth witness s i)) m.
proof.
move=> hsz rgi rgm; rewrite (BitEncoding.BitChunking.nth_flatten x0 n).
- by apply/List.allP => x /mapP [y [_ ->]]; apply hsz.
rewrite (mulzC n) divzMDl 1:/# modzMDl pdiv_small // pmod_small //=.
by rewrite (nth_map witness).
qed.

op ntrue (bs : bool list) = count idfun bs.

lemma ntrue_rcons bs b : ntrue (rcons bs b) = ntrue bs + b2i b.
proof. by rewrite /ntrue -cats1 count_cat; case: b. qed.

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
