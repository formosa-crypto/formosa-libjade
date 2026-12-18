require import AllCore.

(* -------------------------------------------------------------------- *)
(* iter                                                                 *)

lemma iter_fix ['a] (f : 'a -> 'a) (x : 'a) (n : int) : f x = x => iter n f x = x.
proof.
move=> hf; case: (n <= 0) => hn; 1: by rewrite iter0.
by elim/natind: n hn => [n hn /#|n hn ih _]; rewrite iterS //; case: (n <= 0) => h;
  [rewrite iter0 | rewrite ih].
qed.
