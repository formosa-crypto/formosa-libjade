(* -------------------------------------------------------------------- *)
(* Finite maps: any integer measure on the keys is bounded               *)
(* -------------------------------------------------------------------- *)
require import AllCore List FSet FMap.

lemma fmap_bounded ['a 'b] (m : ('a, 'b) fmap) (f : 'a -> int) :
  exists B, forall x, x \in m => f x < B.
proof.
pose B := foldr (fun x b => max b (f x + 1)) 0 (elems (fdom m)).
have h : forall (l : 'a list) x, x \in l => f x < foldr (fun x b => max b (f x + 1)) 0 l.
- by elim=> [|y l ih] x //= [-> | /ih]; smt().
by exists B => x hx; apply h; rewrite -memE mem_fdom.
qed.

(* the second components of the keys with a given first component *)
lemma fmap_bounded_snd ['a 'b] (m : ('a * int, 'b) fmap) (a : 'a) :
  exists B, forall c, (a, c) \in m => c < B.
proof.
have [B hB] := fmap_bounded m (fun (x : 'a * int) => if x.`1 = a then x.`2 else 0).
by exists B => c /hB.
qed.

(* -------------------------------------------------------------------- *)
(* submap: [m'] agrees with [m] on the domain of [m]                    *)

op submap ['a 'b] (m m' : ('a, 'b) fmap) = forall z, z \in m => m'.[z] = m.[z].

lemma submap_mem ['a 'b] (m m' : ('a, 'b) fmap) z : submap m m' => z \in m => z \in m'.
proof. by move=> h hz; rewrite domE h // -domE. qed.

lemma submap_some ['a 'b] (m m' : ('a, 'b) fmap) z b :
  submap m m' => m.[z] = Some b => m'.[z] = Some b.
proof. by move=> h hz; rewrite h // domE hz. qed.

lemma submap_trans ['a 'b] (m1 m2 m3 : ('a, 'b) fmap) :
  submap m1 m2 => submap m2 m3 => submap m1 m3.
proof. by move=> h12 h23 z hz; rewrite h23 1:(submap_mem m1) // h12. qed.

(* -------------------------------------------------------------------- *)
(* fcoll                                                                *)

lemma fcoll_set ['a 'b 'c] (f : 'b -> 'c) (m : ('a, 'b) fmap) x y :
  !fcoll f m => x \notin m => (forall z, z \in frng m => f z <> f y) =>
  !fcoll f m.[x <- y].
proof.
rewrite !fcollPn => h hx hy a b; rewrite !mem_set !get_setE => ha hb hab.
have hfrng : forall c, c \in m => oget m.[c] \in frng m.
- by move=> c hc; rewrite mem_frng rngE /=; exists c; move: hc; rewrite domE; case: (m.[c]).
case: (a = x) => hax; case: (b = x) => hbx.
- smt().
- by have := hy _ (hfrng b _); smt().
- by have := hy _ (hfrng a _); smt().
smt().
qed.
