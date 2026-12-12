require import AllCore CoreUtils List List_extra IntDiv IntMin BitEncoding.
import BS2Int.
from Jasmin require import JWord JModel_x86 JLeakage.
from Spec require import GFq Rq Parameters MLDSA_W32_Rep Symmetric.
from CryptoSpecs require import Keccak1600_Spec.
require import MldsaConstants Agree Avx2red Compaction Prefixarray Rejstream Warraypack.
require import CircuitBindings Bindings JWordExtra JModelExtra.
from JazzEC require import Array4 Array25 Array64 Array136 Array256 Array272 Array2048.
from JazzEC require import WArray272 WArray1024 WArray2048.
require BaseT PreludeT Sha3x4.

(* -------------------------------------------------------------------- *)
(* The four-lane core of the sampler of s1 and s2: each lane is the     *)
(* RejBoundedPoly of its SHAKE256 stream, the nibbles below rej_bound   *)
(* accepted. A nibble z gives 4 - z for Eta = 4, and 2 - (z mod 5) for  *)
(* Eta = 2, where the code reduces modulo 5. The rejection samplers     *)
(* declassify the acceptance bits of the candidates they read: their    *)
(* trace is a function of the acceptance pattern of each lane, proved   *)
(* with their correctness.                                              *)
(* -------------------------------------------------------------------- *)
abstract theory ErrorSamplerT.

clone import BaseT.BaseT as B.
import S R MLDSAParams.
clone PreludeT.PreludeT as PR with theory B <- B.
clone import Sha3x4.Sha3x4T as SX with theory P <- S, theory R <- R.
import Shake256x4.

lemma Eta_cases : Eta = 2 \/ Eta = 4 by smt(param_sets).

lemma rej_boundE : rej_bound = if Eta = 2 then 15 else 9 by done.

(* -------------------------------------------------------------------- *)
clone import Prefixarray.PrefixArray as PA_272_136 with
      op sizeB <- 136,
      op sizeS <- 272,
  theory AB    <- Array136,
  theory AS    <- Array272

  rename "'S" as "_272"
         "'B" as "_136"

  proof *.
realize le_size by done.

(* -------------------------------------------------------------------- *)
clone Warraypack.WArrayPack as WP272 with
      op size <- 272,
  theory A    <- Array272,
  theory WA   <- WArray272
  rename "get" as "WArray272_get"
  proof *.
realize A.WArray272_get_out by exact Array272.get_out.
realize WA.WArray272_get_out by exact WArray272.get_out.
realize WA.WArray272_get16E by exact WArray272.get16E.
realize WA.WArray272_get32E by exact WArray272.get32E.
realize WA.WArray272_get64E by exact WArray272.get64E.
realize WA.WArray272_get128E by exact WArray272.get128E.
realize WA.WArray272_get256E by exact WArray272.get256E.
realize WA.ArrayW8.WArray272_get_out by exact WArray272.ArrayW8.get_out.

clone Warraypack.WArrayPack as WP2048 with
      op size <- 2048,
  theory A    <- Array2048,
  theory WA   <- WArray2048
  rename "get" as "WArray2048_get"
  proof *.
realize A.WArray2048_get_out by exact Array2048.get_out.
realize WA.WArray2048_get_out by exact WArray2048.get_out.
realize WA.WArray2048_get16E by exact WArray2048.get16E.
realize WA.WArray2048_get32E by exact WArray2048.get32E.
realize WA.WArray2048_get64E by exact WArray2048.get64E.
realize WA.WArray2048_get128E by exact WArray2048.get128E.
realize WA.WArray2048_get256E by exact WArray2048.get256E.
realize WA.ArrayW8.WArray2048_get_out by exact WArray2048.ArrayW8.get_out.

import WP272 WP2048.

(* -------------------------------------------------------------------- *)
type rho'  = W8.t Array64.t.
type wpoly = W32.t Array256.t.

(* -------------------------------------------------------------------- *)
(* the 2-block squeeze wrapper: each iteration squeezes one 136-byte    *)
(* block into every lane's next window of the 272-byte buffers          *)
lemma error_4x____shake256_squeeze_multiple_blocks_4xP (data : W8.t list Array4.t)
: hoare[
  M.error_4x____shake256_squeeze_multiple_blocks_4x :
      state \sha3for Array4.map (mk_absorbed) data
    ==>
         res.`1 \sha3for Array4.map (mk_read (136 * 2)) data
      /\ (forall i, 0 <= i < 4 =>
            let b = nth witness [res.`2; res.`3; res.`4; res.`5] i in
            Array272.sub b 0 272 = shake256_slice data.[i] 0 272)
  ].
proof.
proc.
sp.
while (0 <= i <= 2
    /\ state \sha3for Array4.map (mk_read (136 * i)) data
    /\ Array272.sub b0 0 (136 * i) = shake256_slice data.[0] 0 (136 * i)
    /\ Array272.sub b1 0 (136 * i) = shake256_slice data.[1] 0 (136 * i)
    /\ Array272.sub b2 0 (136 * i) = shake256_slice data.[2] 0 (136 * i)
    /\ Array272.sub b3 0 (136 * i) = shake256_slice data.[3] 0 (136 * i)).
- exlim i => i_.
  wp; ecall (shake256_squeezeblock4xP data i_).
  skip => &hr |> hi0 _ hst hs0 hs1 hs2 hs3 hlt r hres hblk /=.
  move: (hblk 0 _) (hblk 1 _) (hblk 2 _) (hblk 3 _) => //= hb0 hb1 hb2 hb3.
  do! split; 1,2: smt().
  - by rewrite sub_window_catE 1:/# hs0
       (shake256_slice_cat_block data.[0] i{hr} r.`2 hi0 hb0).
  - by rewrite sub_window_catE 1:/# hs1
       (shake256_slice_cat_block data.[1] i{hr} r.`3 hi0 hb1).
  - by rewrite sub_window_catE 1:/# hs2
       (shake256_slice_cat_block data.[2] i{hr} r.`4 hi0 hb2).
  by rewrite sub_window_catE 1:/# hs3
     (shake256_slice_cat_block data.[3] i{hr} r.`5 hi0 hb3).
(* entry: nothing is read yet; exit: the two windows cover 272 bytes *)
skip => &hr |> hst; split.
- by do! split; smt(size_shake256_slice size_eq0).
move=> b00 b10 b20 b30 i0 state0 hge2 hi0 hi2 hrel h0 h1 h2 h3.
have ->>: i0 = 2 by smt().
split; first by exact hrel.
move=> j hj0 hj4.
by have [->|[->|[->|->]]] /=: j = 0 \/ j = 1 \/ j = 2 \/ j = 3 by smt().
qed.

(* -------------------------------------------------------------------- *)
(* -------------------------------------------------------------------- *)
(* the abstract nibble-candidate stream: every byte yields TWO          *)
(* candidates, low nibble first; a candidate z is accepted when it is   *)
(* below rej_bound and then contributes the signed coefficient          *)
(* Eta - sred z                                                         *)

op saccept (z : W8.t) : bool = to_uint z < rej_bound.

op sred (z : W8.t) : W8.t = if Eta = 2 then z \umod W8.of_int 5 else z.

op scoeff (z : W8.t) : W32.t = W32.of_int Eta - zeroextu32 (sred z).

op nibbles (b : W8.t) : W8.t list = [b `&` W8.of_int 15; b `>>>` 4].

op [opaque] scands (bs : W8.t list) : W8.t list = flatten (map nibbles bs).

(* -------------------------------------------------------------------- *)
lemma size_nibbles (b : W8.t) : size (nibbles b) = 2.
proof. by rewrite /nibbles. qed.

(* -------------------------------------------------------------------- *)
lemma scands_nil : scands [] = [].
proof. by rewrite /scands. qed.

hint simplify scands_nil.

lemma scands_cons (b : W8.t) (bs : W8.t list) :
  scands (b :: bs) = nibbles b ++ scands bs.
proof. by rewrite /scands /= flatten_cons. qed.

lemma scands_cat (xs ys : W8.t list) :
  scands (xs ++ ys) = scands xs ++ scands ys.
proof. by rewrite /scands map_cat flatten_cat. qed.

lemma size_scands (bs : W8.t list) : size (scands bs) = 2 * size bs.
proof.
elim: bs => [|b bs ih]; first by rewrite scands_nil.
by rewrite scands_cons size_cat size_nibbles ih /#.
qed.

(* -------------------------------------------------------------------- *)
clone Rejstream.RejStream as SRS with
  type cand   <- W8.t,
  type coeff_t <- W32.t,
    op dec1   <- (fun (g : W8.t list) => nibbles (head witness g)),
    op align  <- 1,
    op accept <- saccept,
    op coeff  <- scoeff,
    op rate   <- 136,
    op slice  <- shake256_slice,
  type buf    <- W8.t Array272.t,
    op headb  <- (fun (a : W8.t Array272.t) =>
                    Array136.to_list (PA_272_136.truncatea_136 a))

  rename "reject"    as "sreject"
         "lanes_ok"  as "slanes_ok"
         "blocks_ok" as "sblocks_ok"

  proof *.
realize gt0_align  by done.
realize ge0_rate   by done.
realize align_rate by apply dvd1z.
realize size_slice by exact size_shake256_slice.
realize slice_cat  by exact shake256_slice_cat.

import SRS.

(* the chunked decoder is the nibble stream *)
lemma sdecodeE (bs : W8.t list) : SRS.decode bs = scands bs.
proof.
rewrite /decode chunk1E -map_comp /scands; congr.
by apply eq_map => b @/(\o) /=.
qed.

lemma srejectE (bs : W8.t list) :
  sreject bs = map scoeff (filter saccept (scands bs)).
proof. by rewrite SRS.srejectE sdecodeE. qed.

(* one byte = two candidates, low nibble first *)
lemma sreject1E (b : W8.t) :
  sreject [b]
  = (if saccept (b `&` W8.of_int 15)
     then [scoeff (b `&` W8.of_int 15)] else [])
    ++
    (if saccept (b `>>>` 4)
     then [scoeff (b `>>>` 4)] else []).
proof.
rewrite srejectE /scands /nibbles /= flatten_cons flatten_nil cats0 /=.
by case: (saccept (b `&` W8.of_int 15)); case: (saccept (b `>>>` 4)).
qed.

(* -------------------------------------------------------------------- *)
(* splitting the accepted stream at a byte offset of the buffer         *)
lemma sreject_block (a : W8.t Array272.t) (n m : int) :
  0 <= n => 0 <= m =>
  sreject (Array272.sub a 0 (n + m))
  = sreject (Array272.sub a 0 n) ++ sreject (Array272.sub a n m).
proof.
move=> hn hm; rewrite sub_cat_272 // (_ : 0 + n = n) 1:/#.
by rewrite sreject_cat 1:dvd1z.
qed.

(* -------------------------------------------------------------------- *)
(* the candidate stream of a 16-byte window, in decoded order           *)
lemma scands16E (b00 b01 b02 b03 b04 b05 b06 b07 b08 b09 b10 b11 b12 b13 b14 b15 : W8.t) :
  scands [b00; b01; b02; b03; b04; b05; b06; b07; b08; b09; b10; b11; b12; b13; b14; b15]
  = [b00 `&` W8.of_int 15; b00 `>>>` 4;
     b01 `&` W8.of_int 15; b01 `>>>` 4;
     b02 `&` W8.of_int 15; b02 `>>>` 4;
     b03 `&` W8.of_int 15; b03 `>>>` 4;
     b04 `&` W8.of_int 15; b04 `>>>` 4;
     b05 `&` W8.of_int 15; b05 `>>>` 4;
     b06 `&` W8.of_int 15; b06 `>>>` 4;
     b07 `&` W8.of_int 15; b07 `>>>` 4;
     b08 `&` W8.of_int 15; b08 `>>>` 4;
     b09 `&` W8.of_int 15; b09 `>>>` 4;
     b10 `&` W8.of_int 15; b10 `>>>` 4;
     b11 `&` W8.of_int 15; b11 `>>>` 4;
     b12 `&` W8.of_int 15; b12 `>>>` 4;
     b13 `&` W8.of_int 15; b13 `>>>` 4;
     b14 `&` W8.of_int 15; b14 `>>>` 4;
     b15 `&` W8.of_int 15; b15 `>>>` 4].
proof. by rewrite /scands /= /nibbles /=. qed.

(* -------------------------------------------------------------------- *)
(* SIMD decode: the 32 bytes of the result are the 32 nibble candidates *)
(* of the 16 input bytes, in stream order                               *)
lemma error_4x____bytestream_to_coefficientsP (bs_ : W128.t) :
  hoare[ M.error_4x____bytestream_to_coefficients :
    bytestream = bs_ /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    ==> res = W32u8.pack32 (scands (W16u8.to_list bs_)) ].
proof.
proc; wp; skip => &hr |>.
by rewrite scands16E -nibble_decodeE truncateu8_bcastE.
qed.

(* -------------------------------------------------------------------- *)
(* -------------------------------------------------------------------- *)
(* the coefficient byte of a candidate, as read in the table of the     *)
(* code: Eta - (z mod (2 Eta + 1)), which is Eta - sred z for an        *)
(* accepted candidate; its sign extension is the coefficient            *)
op cbyte (z : W8.t) : W8.t = W8.of_int Eta - (z \umod W8.of_int (2 * Eta + 1)).

lemma cbyteE (z : W8.t) : saccept z => cbyte z = W8.of_int Eta - sred z.
proof.
rewrite /saccept /cbyte /sred rej_boundE; have [->|->] /= := Eta_cases => // hz.
have -> // : z \umod W8.of_int 9 = z.
by apply W8.to_uint_eq; rewrite WE8.to_uintUM /= pmod_small; smt(W8.to_uint_cmp).
qed.

lemma movsx_cbyteE (z : W8.t) : saccept z => MOVSX_u32s8 (cbyte z) = scoeff z.
proof.
move=> hz; rewrite cbyteE // /scoeff MOVSX_u32s8_subE //; 1: smt(Eta_cases).
rewrite /sred; case: (Eta = 2) => _; last by smt(W8.to_uint_cmp).
by rewrite WE8.to_uintUM /=; smt(W8.to_uint_cmp).
qed.

(* -------------------------------------------------------------------- *)
(* the tables of the code: a lane lists cbyte of the 16 nibbles         *)
op ctable2 : W8.t list =
  [W8.of_int 2; W8.of_int 1; W8.of_int 0; W8.of_int (-1); W8.of_int (-2);
   W8.of_int 2; W8.of_int 1; W8.of_int 0; W8.of_int (-1); W8.of_int (-2);
   W8.of_int 2; W8.of_int 1; W8.of_int 0; W8.of_int (-1); W8.of_int (-2);
   W8.of_int 2].

op ctable4 : W8.t list =
  [W8.of_int 4; W8.of_int 3; W8.of_int 2; W8.of_int 1; W8.of_int 0;
   W8.of_int (-1); W8.of_int (-2); W8.of_int (-3); W8.of_int (-4);
   W8.of_int 4; W8.of_int 3; W8.of_int 2; W8.of_int 1; W8.of_int 0;
   W8.of_int (-1); W8.of_int (-2)].

op ctable : W8.t list = if Eta = 2 then ctable2 else ctable4.

lemma eta2_tableE :
  error_4x__ERROR_COEFFICIENTS_ETA2 = W32u8.pack32 (ctable2 ++ ctable2).
proof.
apply W32u8.wordP => i hi; rewrite W32u8.pack32bE // W32u8.bits8_div 1:/# of_uintK /=.
have : i \in iota_ 0 32 by rewrite mem_iota /#.
by rewrite /ctable2 -iotaredE /=; do 31! (case=> [-> // |]); move=> ->.
qed.

lemma eta4_tableE :
  error_4x__ERROR_COEFFICIENTS_ETA4 = W32u8.pack32 (ctable4 ++ ctable4).
proof.
apply W32u8.wordP => i hi; rewrite W32u8.pack32bE // W32u8.bits8_div 1:/# of_uintK /=.
have : i \in iota_ 0 32 by rewrite mem_iota /#.
by rewrite /ctable4 -iotaredE /=; do 31! (case=> [-> // |]); move=> ->.
qed.

(* the lookup of a nibble in a lane of the table *)
lemma ctable_lookup (k : int) : k \in iota_ 0 16 =>
  VPSHUFB_128_B (W16u8.pack16 ctable) (W8.of_int k) = cbyte (W8.of_int k).
proof.
rewrite /ctable /cbyte /ctable2 /ctable4; have [->|->] /= := Eta_cases.
- rewrite -iotaredE /=.
  by move=> [|[|[|[|[|[|[|[|[|[|[|[|[|[|[|]]]]]]]]]]]]]]] ->; rewrite /(\umod) /ulift2 /=.
rewrite -iotaredE /=.
by move=> [|[|[|[|[|[|[|[|[|[|[|[|[|[|[|]]]]]]]]]]]]]]] ->; rewrite /(\umod) /ulift2 /=.
qed.

(* the VPSHUFB of the code maps the candidates to their coefficient     *)
(* bytes                                                                *)
lemma cbyte_lookupE (zs : W8.t list) :
  size zs = 32 => (forall z, z \in zs => to_uint z < 16) =>
  VPSHUFB_256
    (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
     else error_4x__ERROR_COEFFICIENTS_ETA4)
    (W32u8.pack32 zs)
  = W32u8.pack32 (map cbyte zs).
proof.
move=> szzs hnib; apply W32u8.wordP => i hi.
rewrite VPSHUFB_256_bits8 // !W32u8.pack32bE // !get_of_list //.
rewrite (nth_map W8.zero) 1:/#.
have -> : (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
           else error_4x__ERROR_COEFFICIENTS_ETA4) \bits128 (i %/ 16)
          = W16u8.pack16 ctable.
- rewrite /ctable; case: (Eta = 2) => _.
  - by rewrite eta2_tableE pack32_dup_bits128 // /#.
  by rewrite eta4_tableE pack32_dup_bits128 // /#.
have hz : to_uint (nth W8.zero zs i) < 16 by apply hnib; apply mem_nth => /#.
rewrite -(W8.to_uintK (nth W8.zero zs i)) ctable_lookup //.
by rewrite mem_iota; smt(W8.to_uint_cmp).
qed.

(* -------------------------------------------------------------------- *)
(* writing eight dwords at the end of the agreed prefix extends the     *)
(* agreement by the first k of them                                     *)
lemma agree_fill8 (p : wpoly) (old : W32.t list) (w : W256.t) (k : int) :
  0 <= k <= 8 => size old <= 248 =>
  agree p 0 old =>
  agree (Array256.fill (fun i => w \bits32 (i - size old)) (size old) 8 p)
        0 (old ++ take k (W8u32.Pack.to_list (W8u32.unpack32 w))).
proof.
move=> rgk szold; rewrite /agree => hag i rgi rgibase.
rewrite Array256.filliE 1:/#.
move: rgi; rewrite size_cat size_take 1:/# W8u32.Pack.size_to_list => rgi.
rewrite nth_cat.
case: (i < size old) => hio; last first.
- rewrite ifT 1:/# nth_take 1,2:/#.
  rewrite W8u32.Pack.to_listE nth_mkseq 1:/# /=.
  by rewrite W8u32.get_unpack32 1:/#.
rewrite ifF 1:/#.
by have := hag i _ _ => //#.
qed.

(* -------------------------------------------------------------------- *)
(* the shuffle of one 8-candidate group by the row of a mask: the bytes *)
(* selected by the mask come first                                      *)
op shuffled (x : W128.t) (h : W64.t) : W64.t =
  truncateu64 (VPSHUFB_128 x
    (VMOV_64 (W8u8.pack8 (Array2048.sub cOMPACTION_INDEX_TABLE (8 * to_uint h) 8)))).

lemma shuffledP (bs : bool list) (x : W128.t) (h : W64.t) :
  size bs = 8 => to_uint h = bs2int bs =>
  take (count idfun bs) (W8u8.to_list (shuffled x h))
  = mask bs (take 8 (W16u8.to_list x)).
proof.
move=> szbs hh.
have hint2bs : int2bs 8 (bs2int bs) = bs by have := bs2intK bs; rewrite szbs.
rewrite -{1}hint2bs /shuffled hh (shuffle_compact8 x (bs2int bs)).
- by have := bs2int_le2Xs bs; rewrite szbs bs2int_ge0 /= => /#.
by rewrite hint2bs.
qed.

(* -------------------------------------------------------------------- *)
(* the store of one 8-candidate group, whose first dwords are the       *)
(* coefficients of its accepted candidates                              *)
lemma sagree_storeW (p : wpoly) (old : W32.t list) (zs : W8.t list) (w : W256.t) :
  size zs = 8 =>
  take (count idfun (map saccept zs)) (W8u32.Pack.to_list (W8u32.unpack32 w))
  = map scoeff (filter saccept zs) =>
  size old <= 248 =>
  agree p 0 old =>
  agree (Array256.fill (fun i => w \bits32 (i - size old)) (size old) 8 p)
        0 (old ++ map scoeff (filter saccept zs)).
proof.
move=> szzs heq szold hag; rewrite -heq.
have hcle : count idfun (map saccept zs) <= 8.
- by have := count_size idfun (map saccept zs); rewrite size_map szzs.
by apply agree_fill8 => //; smt(count_ge0).
qed.

lemma sagree_store (p : wpoly) (old : W32.t list) (zs : W8.t list)
                   (x : W128.t) (h : W64.t) :
  take 8 (W16u8.to_list x) = map cbyte zs =>
  size zs = 8 =>
  to_uint h = bs2int (map saccept zs) =>
  size old <= 248 =>
  agree p 0 old =>
  agree (Array256.fill
           (fun i => VPMOVSX_8u8_8u32 (shuffled x h) \bits32 (i - size old))
           (size old) 8 p)
        0 (old ++ map scoeff (filter saccept zs)).
proof.
move=> hx szzs hh szold hag; apply sagree_storeW => //.
rewrite VPMOVSX_8u8_8u32_to_listE -map_take (shuffledP (map saccept zs)) ?size_map //.
rewrite hx -map_mask filter_mask' -map_comp -filter_mask'.
by apply eq_in_map => z /mem_filter [hacc _] @/(\o); exact movsx_cbyteE.
qed.

(* -------------------------------------------------------------------- *)
section.

hint simplify b2i0, b2i1.

(* --- acceptance bit of each nibble comparison byte --- *)
lemma rej_bound_rng : 0 <= rej_bound <= 16.
proof. by rewrite rej_boundE; smt(Eta_cases). qed.

lemma msb_loE (b : W8.t) :
  W8.msb ((b `&` W8.of_int 15) - W8.of_int rej_bound) = saccept (b `&` W8.of_int 15).
proof.
by rewrite msb_subE 1:to_uint_lonib_lt16 1:rej_bound_rng /saccept.
qed.

lemma msb_hiE (b : W8.t) :
  W8.msb ((b `>>>` 4) - W8.of_int rej_bound) = saccept (b `>>>` 4).
proof.
by rewrite msb_subE 1:to_uint_hinib_lt16 1:rej_bound_rng /saccept.
qed.

(* --- the 32-candidate acceptance mask of a 16-byte window --- *)
lemma movemask_scands16E (b00 b01 b02 b03 b04 b05 b06 b07 b08 b09 b10 b11 b12 b13 b14 b15 : W8.t) :
  to_uint (zeroextu64 (MOVEMASK_32u8 (VPSUB_32u8
    (W32u8.pack32 (scands [b00; b01; b02; b03; b04; b05; b06; b07; b08; b09; b10; b11; b12; b13; b14; b15]))
    (VPBROADCAST_32u8 (W8.of_int rej_bound)))))
  = bs2int (map saccept (scands [b00; b01; b02; b03; b04; b05; b06; b07; b08; b09; b10; b11; b12; b13; b14; b15])).
proof.
rewrite scands16E.
rewrite VPBROADCAST_32u8_pack32E VPSUB_32u8E /=.
rewrite /MOVEMASK_32u8 /=.
rewrite ?W32u8.pack32bE // ?W32u8.Pack.get_of_list //=.
rewrite !msb_loE !msb_hiE.
by rewrite to_uint_zeroextu64 W32.to_uintE bits2wK //=.
qed.

end section.

(* -------------------------------------------------------------------- *)
(* the write-out step as a proc spec: one 8-candidate group is          *)
(* compacted, sign-extended and stored; the mask window advances        *)
lemma popcnt_lea8 (bf h : W64.t) (bs : bool list) :
  size bs = 8 => to_uint h = bs2int bs => to_uint bf <= 1024 =>
  to_uint (LEA_64 (bf + W64.of_int 4 * (POPCNT_64 h).`6))
  = to_uint bf + 4 * count idfun bs.
proof.
move=> szbs hh hbf; rewrite /LEA_64 popcnt6E (popcnt_count8 _ bs) //.
have hcle : count idfun bs <= 8 by have := count_size idfun bs; rewrite szbs.
by rewrite W64.to_uintD_small W64.to_uintM_small !of_uintK /=; smt(count_ge0).
qed.

lemma error_4x____write_out_8_acceptedP
  (p_ : wpoly) (old : W32.t list) (zs : W8.t list)
  (bf_ g_ : W64.t) (cb_ : W128.t) :
hoare[ M.error_4x____write_out_8_accepted :
     error = p_ /\ bytes_filled = bf_ /\ good = g_
  /\ coefficient_block = cb_
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ take 8 (W16u8.to_list cb_) = map cbyte zs
  /\ size zs = 8
  /\ to_uint g_ = bs2int (map saccept zs)
  /\ size old <= 248
  /\ to_uint bf_ = 4 * size old
  /\ agree p_ 0 old
  ==>
     agree res.`1 0 (old ++ map scoeff (filter saccept zs))
  /\ to_uint res.`2 = 4 * size (old ++ map scoeff (filter saccept zs)) ].
proof.
proc; wp; skip => &hr |> hcb szzs hgood szold hbf hag.
have szmap : size (map saccept zs) = 8 by rewrite size_map szzs.
have hm : 0 <= bs2int (map saccept zs) < 256.
- by rewrite bs2int_ge0 /=; have := bs2int_le2Xs (map saccept zs); rewrite szmap.
have hidx : to_uint (W64.of_int 8 * good{hr}) = 8 * to_uint good{hr}.
- by rewrite W64.to_uintM_small of_uintK //= /#.
split.
- rewrite WArray2048_get64E 1:hidx 1:/#.
  rewrite wpoly_set256_alignedE 1,2:#smt:(size_ge0).
  rewrite (_ : to_uint bytes_filled{hr} %/ 4 = size old) 1:/# hidx.
  rewrite -truncateu64_128E.
  by apply sagree_store.
rewrite (popcnt_lea8 _ _ (map saccept zs)) // 1:/#.
rewrite size_cat size_map size_filter.
rewrite (count_map saccept idfun) hbf /preim /idfun /=.
by ring.
qed.

(* the same, the mask being the low byte of good_overall                *)
lemma error_4x____write_out_8_coefficientsP
  (p_ : wpoly) (old : W32.t list) (zs zs' : W8.t list)
  (bf_ go_ : W64.t) (cb_ : W128.t) :
hoare[ M.error_4x____write_out_8_coefficients :
     error = p_ /\ bytes_filled = bf_ /\ good_overall = go_
  /\ coefficient_block = cb_
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ take 8 (W16u8.to_list cb_) = map cbyte zs
  /\ size zs = 8
  /\ to_uint go_ = bs2int (map saccept (zs ++ zs'))
  /\ size old <= 248
  /\ to_uint bf_ = 4 * size old
  /\ agree p_ 0 old
  ==>
     agree res.`1 0 (old ++ map scoeff (filter saccept zs))
  /\ to_uint res.`2 = 4 * size (old ++ map scoeff (filter saccept zs))
  /\ to_uint res.`3 = bs2int (map saccept zs') ].
proof.
proc.
ecall (error_4x____write_out_8_acceptedP p_ old zs bf_
         (zeroextu64 (truncateu8 go_)) cb_).
wp; skip => &hr |> hcb szzs hgo szold hbf hag.
have szmap : size (map saccept zs) = 8 by rewrite size_map szzs.
split.
- rewrite W8u8.zeroext_truncateu8_and /=.
  rewrite (and255_bs2int _ (map saccept (zs ++ zs'))) // map_cat.
  by rewrite (_ : 8 = size (map saccept zs)) 1:szmap // take_size_cat.
rewrite (shr8_bs2int _ (map saccept (zs ++ zs'))) // map_cat.
by rewrite (_ : 8 = size (map saccept zs)) 1:szmap // drop_size_cat.
qed.

(* ==================================================================== *)
(* The vectorized rejection loop with its integrated scalar tail        *)
(* ==================================================================== *)

lemma sub16E_272 (a : W8.t Array272.t) (k : int) :
  Array272.sub a k 16 = [a.[k]; a.[k + 1]; a.[k + 2]; a.[k + 3]; a.[k + 4]; a.[k + 5]; a.[k + 6]; a.[k + 7]; a.[k + 8]; a.[k + 9]; a.[k + 10]; a.[k + 11]; a.[k + 12]; a.[k + 13]; a.[k + 14]; a.[k + 15]].
proof. by rewrite /sub /mkseq -iotaredE /=. qed.

lemma sub4E_272 (a : W8.t Array272.t) (k : int) :
  Array272.sub a k 4 = [a.[k]; a.[k + 1]; a.[k + 2]; a.[k + 3]].
proof. by rewrite /sub /mkseq -iotaredE /=. qed.

lemma scands_nib (bs : W8.t list) (z : W8.t) :
  z \in scands bs => to_uint z < 16.
proof.
rewrite /scands => /flattenP [l] [] /mapP [b] [_ ->].
rewrite /nibbles /= => -[->|->].
- exact to_uint_lonib_lt16.
- exact to_uint_hinib_lt16.
qed.

(* the vector loops: the first off bytes of the buffer are consumed,   *)
(* the polynomial holds their accepted coefficients, bf bytes of them   *)
op svsampled (b : W8.t Array272.t) (p : wpoly) (bf off : int) =
     off <= 272
  /\ 4 %| off
  /\ bf <= 1024
  /\ bf = 4 * size (sreject (Array272.sub b 0 off))
  /\ agree p 0 (sreject (Array272.sub b 0 off)).

(* -------------------------------------------------------------------- *)
(* a 4-byte window carries 8 candidates, hence at most 8 coefficients   *)
lemma size_window4_le8 (b : W8.t Array272.t) (off : int) :
  size (map scoeff (filter saccept (scands (Array272.sub b off 4)))) <= 8.
proof.
rewrite size_map size_filter.
have := count_size saccept (scands (Array272.sub b off 4)).
by rewrite size_scands Array272.size_sub /#.
qed.

(* consuming one 4-byte window appends its accepted coefficients        *)
lemma sreject_window4 (b : W8.t Array272.t) (off : int) :
  0 <= off => off + 4 <= 272 =>
  sreject (Array272.sub b 0 (off + 4))
  = sreject (Array272.sub b 0 off)
    ++ map scoeff (filter saccept (scands (Array272.sub b off 4))).
proof.
by move=> h1 h2; rewrite sreject_block ~-1:/# -srejectE.
qed.

(* the vectorized advance: writing out one 4-byte window re-establishes *)
(* the loop invariant at the next offset                                *)
lemma svsampled_advance4 (b : W8.t Array272.t) (p : wpoly) (bf off off' : int) :
  off' = off + 4 =>
  0 <= off => off' <= 272 => 4 %| off =>
  4 * size (sreject (Array272.sub b 0 off)) <= 992 =>
  bf = 4 * size (sreject (Array272.sub b 0 off)
         ++ map scoeff (filter saccept (scands (Array272.sub b off 4)))) =>
  agree p 0 (sreject (Array272.sub b 0 off)
         ++ map scoeff (filter saccept (scands (Array272.sub b off 4)))) =>
  svsampled b p bf off'.
proof.
move=> -> ge0_off hle hdvd hlt hbf hag.
have hle8 := size_window4_le8 b off.
rewrite /svsampled sreject_window4 ~-1:/#.
split*.
- by smt().
- by smt().
- by smt(size_cat size_ge0).
- exact hbf.
exact hag.
qed.

(* the offsets stay below 272, so their bumps do not wrap               *)
lemma to_uintD_small16 (w : W64.t) (n : int) :
  0 <= n <= 16 => to_uint w <= 272 =>
  to_uint (w + W64.of_int n) = to_uint w + n.
proof.
by move=> hn hw; rewrite to_uintD_small of_uintK pmod_small /#.
qed.

(* -------------------------------------------------------------------- *)
(* The write-out spec in the vectorized loop's own vocabulary: writing  *)
(* out the 4-byte window at [off] of a buffer whose remaining chunk     *)
(* covers [rest] more bytes advances the sampling state to off + 4.     *)
lemma write_out_windowP (p_ : wpoly) (b : W8.t Array272.t) (off rest : int)
                        (bf_ go_ : W64.t) (cb_ : W128.t) :
hoare[ M.error_4x____write_out_8_coefficients :
     error = p_ /\ bytes_filled = bf_ /\ good_overall = go_
  /\ coefficient_block = cb_
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ 0 <= off /\ 4 %| off /\ 0 <= rest
  /\ off + 4 + rest <= 272
  /\ take 8 (W16u8.to_list cb_) = map cbyte (scands (Array272.sub b off 4))
  /\ to_uint go_ = bs2int (map saccept (scands (Array272.sub b off (4 + rest))))
  /\ to_uint bf_ <= 992
  /\ to_uint bf_ = 4 * size (sreject (Array272.sub b 0 off))
  /\ agree p_ 0 (sreject (Array272.sub b 0 off))
  ==>
     svsampled b res.`1 (to_uint res.`2) (off + 4)
  /\ to_uint res.`2 <= to_uint bf_ + 32
  /\ to_uint res.`3 = bs2int (map saccept (scands (Array272.sub b (off + 4) rest))) ].
proof.
proc*.
ecall (error_4x____write_out_8_coefficientsP p_
        (sreject (Array272.sub b 0 off))
        (scands (Array272.sub b off 4))
        (scands (Array272.sub b (off + 4) rest))
        bf_ go_ cb_).
auto=> &hr |> ge0_off hdvd ge0_rest hle hcb hgo hlt hbf hag.
do ! split.
- by rewrite size_scands size_sub.
- by move: hgo; rewrite PA_272_136.sub_cat_272 // scands_cat.
- by smt(size_ge0).
move=> _ _ _ result hragree hrsz hrgo.
split; 1: by apply (svsampled_advance4 _ _ _ off) => //; smt().
by rewrite hrsz hbf size_cat; have := size_window4_le8 b off; smt().
qed.

(* the same for the write-out of an accepted mask, the vectorized tail  *)
(* passing the mask of the window itself                                *)
lemma write_out_acceptedP (p_ : wpoly) (b : W8.t Array272.t) (off : int)
                          (bf_ g_ : W64.t) (cb_ : W128.t) :
hoare[ M.error_4x____write_out_8_accepted :
     error = p_ /\ bytes_filled = bf_ /\ good = g_
  /\ coefficient_block = cb_
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ 0 <= off /\ 4 %| off /\ off + 4 <= 272
  /\ take 8 (W16u8.to_list cb_) = map cbyte (scands (Array272.sub b off 4))
  /\ to_uint g_ = bs2int (map saccept (scands (Array272.sub b off 4)))
  /\ to_uint bf_ <= 992
  /\ to_uint bf_ = 4 * size (sreject (Array272.sub b 0 off))
  /\ agree p_ 0 (sreject (Array272.sub b 0 off))
  ==>
     svsampled b res.`1 (to_uint res.`2) (off + 4)
  /\ to_uint res.`2 <= to_uint bf_ + 32 ].
proof.
proc*.
ecall (error_4x____write_out_8_acceptedP p_
        (sreject (Array272.sub b 0 off))
        (scands (Array272.sub b off 4))
        bf_ g_ cb_).
auto=> &hr |> ge0_off hdvd hle hcb hg hlt hbf hag.
do ! split.
- by rewrite size_scands size_sub.
- by smt(size_ge0).
move=> _ _ result hragree hrsz.
split; 1: by apply (svsampled_advance4 _ _ _ off) => //; smt().
by rewrite hrsz hbf size_cat; have := size_window4_le8 b off; smt().
qed.

(* -------------------------------------------------------------------- *)
(* writing out the four windows of a 16-byte block                      *)
lemma write_out_blockP (p_ : wpoly) (b : W8.t Array272.t) (off : int)
                       (bf_ go_ : W64.t) (co_ : W256.t) :
hoare[ M.error_4x____write_out_32_coefficients :
     error = p_ /\ bytes_filled = bf_ /\ good_overall = go_ /\ coefficients = co_
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ 0 <= off /\ 4 %| off /\ off + 16 <= 272
  /\ co_ = W32u8.pack32 (map cbyte (scands (Array272.sub b off 16)))
  /\ to_uint go_ = bs2int (map saccept (scands (Array272.sub b off 16)))
  /\ to_uint bf_ <= 896
  /\ to_uint bf_ = 4 * size (sreject (Array272.sub b 0 off))
  /\ agree p_ 0 (sreject (Array272.sub b 0 off))
  ==>
     svsampled b res.`1 (to_uint res.`2) (off + 16) ].
proof.
proc.
seq 2 : (
     shuffle_table_pointer = cOMPACTION_INDEX_TABLE /\ coefficients = co_
  /\ 0 <= off /\ 4 %| off /\ off + 16 <= 272
  /\ co_ = W32u8.pack32 (map cbyte (scands (Array272.sub b off 16)))
  /\ to_uint bf_ <= 896
  /\ svsampled b error (to_uint bytes_filled) (off + 4)
  /\ to_uint bytes_filled <= to_uint bf_ + 32
  /\ to_uint good_overall = bs2int (map saccept (scands (Array272.sub b (off + 4) 12)))
  /\ coefficient_block = VEXTRACTI128 co_ W8.zero
).
- ecall (write_out_windowP p_ b off 12 bf_ go_ (VEXTRACTI128 co_ W8.zero)).
  auto=> &hr |> ge0_off hdvd hle hgo hbf896 hbf hag.
  split; last by smt().
  rewrite !sub4E_272 !sub16E_272 scands16E /scands /= /nibbles /=.
  by rewrite VEXTRACTI128_0_pack32E /=.
exlim error, bytes_filled, good_overall => p1 bf1 go1.
seq 2 : (
     shuffle_table_pointer = cOMPACTION_INDEX_TABLE /\ coefficients = co_
  /\ 0 <= off /\ 4 %| off /\ off + 16 <= 272
  /\ co_ = W32u8.pack32 (map cbyte (scands (Array272.sub b off 16)))
  /\ to_uint bf_ <= 896
  /\ svsampled b error (to_uint bytes_filled) (off + 8)
  /\ to_uint bytes_filled <= to_uint bf_ + 64
  /\ to_uint good_overall = bs2int (map saccept (scands (Array272.sub b (off + 8) 8)))
).
- ecall (write_out_windowP p1 b (off + 4) 8 bf1 go1
           (VPSRLDQ_128 (VEXTRACTI128 co_ W8.zero) (W8.of_int 8))).
  auto=> &hr |> ge0_off hdvd hle hbf896 hsv hbf hgo.
  move: hsv => @/svsampled [#] hoffle hdvd4 hbfle hsz hag.
  split; last by smt().
  do ! split; 1,2,4,5,6: smt().
  rewrite !sub4E_272 !sub16E_272 scands16E /scands /= /nibbles /=.
  by rewrite VEXTRACTI128_0_pack32E VPSRLDQ8_pack16E /=.
exlim error, bytes_filled, good_overall => p2 bf2 go2.
seq 2 : (
     shuffle_table_pointer = cOMPACTION_INDEX_TABLE /\ coefficients = co_
  /\ 0 <= off /\ 4 %| off /\ off + 16 <= 272
  /\ co_ = W32u8.pack32 (map cbyte (scands (Array272.sub b off 16)))
  /\ to_uint bf_ <= 896
  /\ svsampled b error (to_uint bytes_filled) (off + 12)
  /\ to_uint bytes_filled <= to_uint bf_ + 96
  /\ to_uint good_overall = bs2int (map saccept (scands (Array272.sub b (off + 12) 4)))
  /\ coefficient_block = VEXTRACTI128 co_ W8.one
).
- ecall (write_out_windowP p2 b (off + 8) 4 bf2 go2 (VEXTRACTI128 co_ W8.one)).
  auto=> &hr |> ge0_off hdvd hle hbf896 hsv hbf hgo.
  move: hsv => @/svsampled [#] hoffle hdvd4 hbfle hsz hag.
  split; last by smt().
  do ! split; 1,2,4,5,6: smt().
  rewrite !sub4E_272 !sub16E_272 scands16E /scands /= /nibbles /=.
  by rewrite VEXTRACTI128_1_pack32E /=.
exlim error, bytes_filled, good_overall => p3 bf3 go3.
ecall (write_out_windowP p3 b (off + 12) 0 bf3 go3
         (VPSRLDQ_128 (VEXTRACTI128 co_ W8.one) (W8.of_int 8))).
auto=> &hr |> ge0_off hdvd hle hbf896 hsv hbf hgo.
move: hsv => @/svsampled [#] hoffle hdvd4 hbfle hsz hag.
do ! split; 1,2,4,5,6: smt().
rewrite !sub4E_272 !sub16E_272 scands16E /scands /= /nibbles /=.
by rewrite VEXTRACTI128_1_pack32E VPSRLDQ8_pack16E /=.
qed.

(* -------------------------------------------------------------------- *)
(* the candidate stream contributed by one nibble                       *)
abbrev halfstep (c : W8.t) : W32.t list =
  if saccept c then [scoeff c] else [].

(* the scalar reduction of the code, for Eta = 2                        *)
op sred32 (c : W32.t) : W32.t =
  if Eta = 2 then c - ((c * W32.of_int 205) `>>` W8.of_int 10) * W32.of_int 5 else c.

lemma red5_scalarE (n : W8.t) : to_uint n < 15 =>
  zeroextu32 n - ((zeroextu32 n * W32.of_int 205) `>>` W8.of_int 10) * W32.of_int 5
  = zeroextu32 (n \umod W8.of_int 5).
proof.
move=> hn; have hc := W8.to_uint_cmp n.
have h1 : to_uint (zeroextu32 n * W32.of_int 205) = to_uint n * 205.
- by rewrite W32.to_uintM_small W4u8.to_uint_zeroextu32 /=; smt().
have h2 : to_uint ((zeroextu32 n * W32.of_int 205) `>>` W8.of_int 10)
          = to_uint n * 205 %/ 1024.
- by rewrite /(`>>`) /= W32.to_uint_shr //= h1.
have hq : to_uint n * 205 %/ 1024 <= 2 by smt().
have h3 : to_uint (((zeroextu32 n * W32.of_int 205) `>>` W8.of_int 10) * W32.of_int 5)
          = to_uint n * 205 %/ 1024 * 5.
- by rewrite W32.to_uintM_small h2 /=; smt().
apply W32.to_uint_eq; rewrite W32.to_uintB.
- by rewrite uleE h3 W4u8.to_uint_zeroextu32; smt().
rewrite h3 !W4u8.to_uint_zeroextu32 WE8.to_uintUM /=.
have : to_uint n \in iota_ 0 15 by rewrite mem_iota /#.
move: (to_uint n) => c.
by rewrite -iotaredE /= => -[|[|[|[|[|[|[|[|[|[|[|[|[|[|]]]]]]]]]]]]]] ->.
qed.

lemma scoeffE (n : W8.t) : saccept n =>
  - (sred32 (zeroextu32 n) - W32.of_int Eta) = scoeff n.
proof.
move=> hn; rewrite /scoeff /sred32 /sred.
case: (Eta = 2) => heta /=; last by ring.
by move: hn; rewrite /saccept rej_boundE heta /= => hn; rewrite red5_scalarE //; ring.
qed.

lemma zext_and15E (b : W8.t) :
  zeroextu32 b `&` W32.of_int 15 = zeroextu32 (b `&` W8.of_int 15).
proof.
rewrite !zext32_8E.
apply W32.wordP; apply/allP_range.
rewrite /range -iotaredE /=.
rewrite !W32.of_intwE /W32.int_bit /=.
by rewrite !W8.of_intwE /W8.int_bit /=.
qed.

lemma zext_shr4E (b : W8.t) :
  zeroextu32 b `>>` W8.of_int 4 = zeroextu32 (b `>>>` 4).
proof.
rewrite !zext32_8E /(`>>`) of_uintK /=.
apply W32.wordP; apply/allP_range.
rewrite /range -iotaredE /=.
by rewrite ?W32.get_out // ?W8.get_out //= ?orbF; rewrite !W8.get_to_uint /=.
qed.

(* -------------------------------------------------------------------- *)
(* at most two accepted candidates per byte                             *)
lemma size_sreject_sub (b : W8.t Array272.t) (n : int) :
  0 <= n <= 272 => size (sreject (Array272.sub b 0 n)) <= 2 * n.
proof.
move=> hn; rewrite srejectE size_map size_filter.
by have := count_size saccept (scands (Array272.sub b 0 n)); rewrite size_scands size_sub /#.
qed.

(* -------------------------------------------------------------------- *)
(* the candidate loop: the coefficients of the first n candidates of    *)
(* the buffer                                                           *)
op nsamp (b : W8.t Array272.t) (n : int) : W32.t list =
  map scoeff (filter saccept (take n (scands (Array272.sub b 0 272)))).

lemma nsamp_bytes (b : W8.t Array272.t) (off : int) : 0 <= off <= 272 =>
  nsamp b (2 * off) = sreject (Array272.sub b 0 off).
proof.
move=> hoff; rewrite /nsamp srejectE (_ : 272 = off + (272 - off)) 1:/#.
rewrite PA_272_136.sub_cat_272 1,2:/# scands_cat.
have hsz : size (scands (Array272.sub b 0 off)) = 2 * off.
- by rewrite size_scands size_sub /#.
by rewrite -hsz take_size_cat.
qed.

lemma nsamp_full (b : W8.t Array272.t) :
  nsamp b 544 = sreject (Array272.sub b 0 272).
proof. by rewrite (nsamp_bytes b 272). qed.

(* candidate n: the low nibble of byte n / 2, then its high nibble      *)
lemma nth_scands (b : W8.t Array272.t) (n : int) : 0 <= n < 544 =>
  nth W8.zero (scands (Array272.sub b 0 272)) n
  = if n %% 2 = 0 then b.[n %/ 2] `&` W8.of_int 15 else b.[n %/ 2] `>>>` 4.
proof.
move=> hn; pose k := n %/ 2.
rewrite (_ : 272 = k + (272 - k)) 1:/# PA_272_136.sub_cat_272 1,2:/# scands_cat.
rewrite nth_cat size_scands size_sub 1:/# ifF 1:/#.
rewrite (_ : 272 - k = 1 + (271 - k)) 1:/# PA_272_136.sub_cat_272 1,2:/# scands_cat.
rewrite sub1E_272 /= (_ : scands [b.[k]] = nibbles b.[k]).
- by rewrite /scands /= flatten_cons flatten_nil cats0.
rewrite /nibbles /=; case: (n %% 2 = 0) => hp.
- by rewrite (_ : n - 2 * k = 0) 1:/#.
by rewrite (_ : n - 2 * k = 1) 1:/#.
qed.

lemma nsampS (b : W8.t Array272.t) (n : int) : 0 <= n < 544 =>
  nsamp b (n + 1)
  = nsamp b n ++ halfstep (nth W8.zero (scands (Array272.sub b 0 272)) n).
proof.
move=> hn; rewrite /nsamp (take_nth W8.zero) 1:size_scands 1:size_sub 1:/# 1:/#.
rewrite -cats1 filter_cat map_cat /=.
by case: (saccept (nth W8.zero (scands (Array272.sub b 0 272)) n)).
qed.

(* -------------------------------------------------------------------- *)
(* the candidate of the last loop, and its acceptance bit               *)
lemma cand_extractE (b : W8.t) (n : W64.t) :
  SHRX_32 (zeroextu32 b) ((truncateu32 n `&` W32.one) `<<` W8.of_int 2) `&` W32.of_int 15
  = zeroextu32 (if to_uint n %% 2 = 0 then b `&` W8.of_int 15 else b `>>>` 4).
proof.
have hs : to_uint ((truncateu32 n `&` W32.one) `<<` W8.of_int 2) = 4 * (to_uint n %% 2).
- rewrite /(`<<`) /= W32.to_uint_shl //= (_ : W32.one = W32.of_int (2 ^ 1 - 1)) //.
  rewrite W32.to_uint_and_mod //=.
  rewrite -truncateu32_64E /truncateu32 of_uintK /= modz_dvd //.
  by rewrite pmod_small /#.
rewrite /SHRX_32 hs; case: (to_uint n %% 2 = 0) => hp.
- by rewrite hp /= WE32.shr0 zext_and15E.
have -> /= : to_uint n %% 2 = 1 by smt().
have := zext_shr4E b; rewrite /(`>>`) /= => ->.
rewrite zext_and15E; congr.
apply W8.wordP => i hi; rewrite W8.andwE W8.of_intwE /W8.int_bit /= hi /=.
case: (i < 4) => h4; last by rewrite W8.get_out /#.
have : i \in iota_ 0 4 by rewrite mem_iota /#.
by rewrite -iotaredE /= => -[|[|[|]]] ->.
qed.

lemma accepted_bitE (z : W8.t) : to_uint z < 16 =>
  to_uint (zeroextu64 ((zeroextu32 z - W32.of_int rej_bound) `>>` W8.of_int 31))
  = b2i (saccept z).
proof.
move=> hz; have hb := rej_bound_rng.
have hzK : to_uint (zeroextu32 z) = to_uint z by rewrite W4u8.to_uint_zeroextu32.
have hbK : to_uint (W32.of_int rej_bound) = rej_bound by rewrite of_uintK pmod_small /#.
rewrite to_uint_zeroextu64 /(`>>`) /= WE32.to_uint_shr_msb.
by rewrite WE32.msb_sub ?hzK ?hbK /= 1,2:/#.
qed.

(* the acceptance bit as the test of the one-block sampler              *)
lemma accept_neqE (z : W8.t) : to_uint z < 16 =>
  ((zeroextu32 z - W32.of_int rej_bound) `>>` W8.of_int 31 <> W32.zero)
  = saccept z.
proof.
move=> /accepted_bitE; rewrite to_uint_zeroextu64 => h.
case: (saccept z) h => /= h.
- by rewrite eqT; apply/negP => h0; move: h; rewrite h0 /= /b2i.
by apply/negbTE; rewrite negbK; apply W32.to_uint_eq; rewrite h /b2i.
qed.

(* ==================================================================== *)

(* -------------------------------------------------------------------- *)
(* Patterns                                                             *)

(* the acceptance bits of the candidates of a byte string               *)
op sbits (bs : W8.t list) : bool list = map saccept (scands bs).

(* the prefix of a bit stream up to its k-th accepted bit               *)
op pref (k : int) (bs : bool list) : bool list =
  with bs = [] => []
  with bs = b :: bs' => if k <= 0 then [] else b :: pref (k - b2i b) bs'.

(* the declassified acceptance bit of one candidate                     *)
op w32b (b : bool) : JLeakage.leakage = Leak_W32 (W32.of_int (b2i b)).

(* -------------------------------------------------------------------- *)
(* The trace of rejection_sample_multiple_blocks on the 544 candidates  *)
(* of its 272 bytes, bs their acceptance bits. At offset o (in          *)
(* candidates), with ccnt bs o of them accepted, the code declassifies  *)
(* the next csz bs o bits: the 32-bit masks of the first 8 blocks of 16 *)
(* bytes, then 32-bit masks while 32 more coefficients fit, then 8-bit  *)
(* masks while 8 more fit, then single bits while coefficients are      *)
(* missing, up to the end of the buffer.                                *)
op ccnt (bs : bool list) (o : int) : int = count idfun (take o bs).

op csz (bs : bool list) (o : int) : int =
  if 544 <= o then 0
  else if o < 256 then 32
  else if o <= 512 /\ ccnt bs o <= 224 then 32
  else if o <= 512 /\ ccnt bs o <= 248 then 8
  else if ccnt bs o < 256 then 1 else 0.

op chunk (bs : bool list) (o s : int) : JLeakage.leakage =
  if s = 1 then w32b (nth false bs o)
  else Leak_W64 (W64.of_int (bs2int (take s (drop o bs)))).

op mstep (bs : bool list) (st : int * leakages) : int * leakages =
  if csz bs st.`1 = 0 then st
  else (st.`1 + csz bs st.`1, st.`2 ++ [chunk bs st.`1 (csz bs st.`1)]).

(* every step reads at least one candidate: 544 steps reach the end     *)
op mb_leak (bs : bool list) : leakages = (iter 544 (mstep bs) (0, [])).`2.

(* -------------------------------------------------------------------- *)
(* The trace of a batch of lanes (__sample_polynomials) from their      *)
(* patterns: the traces of the 544 first candidates of the lanes (two   *)
(* SHAKE256 blocks), then per round k >= 2 the single bits of block k   *)
(* of every lane still incomplete (the pattern of a complete lane is    *)
(* over). The rounds stop when every lane is complete.                  *)
op seg0 (p : bool list) : leakages = mb_leak p.

op segk (k : int) (p : bool list) : leakages = map w32b (take 272 (drop (272 * k) p)).

op nblocks (ps : bool list list) : int =
  foldr (fun (p : bool list) n => max n ((size p + 271) %/ 272)) 0 ps.

op lanes_leak (ps : bool list list) : leakages =
  flatten (map seg0 ps) ++
  flatten (map (fun k => flatten (map (segk k) ps)) (range 2 (nblocks ps))).

(* ExpandS: the l + k polynomials by batches of 4 lanes (3 in the last  *)
(* batch of ML-DSA-65 and ML-DSA-87)                                    *)
op batches (ps : bool list list) : bool list list list =
  mkseq (fun j => take 4 (drop (4 * j) ps)) ((size ps + 3) %/ 4).

op ev_leak (ps : bool list list) : leakages = flatten (map lanes_leak (batches ps)).

(* ==================================================================== *)
(* Patterns                                                             *)
(* ==================================================================== *)

lemma pref_le0 (k : int) (bs : bool list) : k <= 0 => pref k bs = [].
proof. by case: bs => //= b bs ->. qed.

lemma pref_all (k : int) (bs : bool list) : count idfun bs < k => pref k bs = bs.
proof. by elim: bs k => //= b bs ih k hk; rewrite ifF 1:#smt:(count_ge0) ih // /#. qed.

lemma pref_cat_lt (k : int) (x y : bool list) :
  count idfun x < k => pref k (x ++ y) = x ++ pref (k - count idfun x) y.
proof.
elim: x k => [|b x ih] k hk /=; 1: done.
rewrite ifF 1:#smt:(count_ge0) ih 1:/#.
by congr; congr; rewrite /b2i /idfun /=; smt().
qed.

lemma pref_cat_ge (k : int) (x y : bool list) :
  k <= count idfun x => pref k (x ++ y) = pref k x.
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
  0 <= k <= count idfun x => count idfun (pref k x) = k.
proof.
elim: x k => [|b x ih] k hk /=; 1: smt().
case: (k <= 0) => hk0 /=; 1: smt().
by rewrite ih; move: hk; rewrite /b2i /idfun /=; smt().
qed.

(* a read of s bits after a prefix holding at most k - s accepted ones  *)
(* lies in the pattern                                                  *)
lemma pref_read (k : int) (S : bool list) (o s : int) :
  0 < s => count idfun (take o S) + s <= k => k <= count idfun S =>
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
  0 <= m => 0 <= k <= count idfun (take m S) => size (pref k S) <= m.
proof.
move=> hm hk; rewrite -(cat_take_drop m S) pref_cat_ge 1:/#.
by have := size_pref k (take m S); have := size_take_le m S hm; smt().
qed.

(* -------------------------------------------------------------------- *)
(* The acceptance bits of a byte string                                 *)
lemma sbits_cat (x y : W8.t list) : sbits (x ++ y) = sbits x ++ sbits y.
proof. by rewrite /sbits scands_cat map_cat. qed.

lemma size_sbits (x : W8.t list) : size (sbits x) = 2 * size x.
proof. by rewrite /sbits size_map size_scands. qed.

lemma count_sbits (x : W8.t list) : count idfun (sbits x) = size (sreject x).
proof. by rewrite /sbits SRS.srejectE size_map size_filter count_map sdecodeE /preim. qed.

(* -------------------------------------------------------------------- *)
(* The trace of multiple_blocks                                         *)

lemma iter_fix ['a] (f : 'a -> 'a) (x : 'a) (n : int) : f x = x => iter n f x = x.
proof.
move=> hf; case: (n <= 0) => hn; 1: by rewrite iter0.
by elim/natind: n hn => [n hn /#|n hn ih _]; rewrite iterS //; case: (n <= 0) => h;
  [rewrite iter0 | rewrite ih].
qed.

lemma iter_add ['a] (f : 'a -> 'a) (x : 'a) (a b : int) :
  0 <= a => 0 <= b => iter (a + b) f x = iter a f (iter b f x).
proof.
move=> ha hb; elim/natind: a ha => [a ha0 ha|a ha ih _].
- by rewrite (_ : a = 0) 1:/# /= (iter0 0).
by rewrite (_ : a + 1 + b = (a + b) + 1) 1:/# !iterS 1,2:/# ih.
qed.

lemma csz_ge0 (bs : bool list) (o : int) : 0 <= csz bs o.
proof. by rewrite /csz /#. qed.

(* the trace, read at a state where the code stops                      *)
lemma mb_leakE (bs : bool list) (n o : int) (l : leakages) :
  0 <= n <= 544 => iter n (mstep bs) (0, []) = (o, l) => csz bs o = 0 => mb_leak bs = l.
proof.
move=> hn hit h0; rewrite /mb_leak (_ : 544 = (544 - n) + n) 1:/# iter_add 1,2:/# hit.
by rewrite iter_fix // /mstep /= h0.
qed.

(* the trace only reads the bits of a prefix that holds its reads       *)
lemma mstep_prefix (y : bool list) (m : int) (st : int * leakages) :
  0 <= st.`1 <= m =>
  (csz y st.`1 <> 0 => st.`1 + csz y st.`1 <= m) =>
  mstep (take m y) st = mstep y st.
proof.
move=> ho hr.
have ht : take st.`1 (take m y) = take st.`1 y by rewrite take_take ifT 1:/#.
have hc : csz (take m y) st.`1 = csz y st.`1 by rewrite /csz /ccnt ht.
rewrite /mstep hc; case: (csz y st.`1 = 0) => // hs.
have hr' := hr hs; have := csz_ge0 y st.`1 => hs0.
rewrite /chunk; case: (csz y st.`1 = 1) => h1.
- by rewrite nth_take /#.
have [h0 hm] := ho; have hm0 : 0 <= m by smt().
by rewrite drop_take // take_take ifT 1:/#.
qed.

lemma iter_prefix (y : bool list) (m : int) :
  0 <= m =>
  (forall n, 0 <= n =>
     csz y (iter n (mstep y) (0, [])).`1 <> 0 =>
     (iter n (mstep y) (0, [])).`1 + csz y (iter n (mstep y) (0, [])).`1 <= m) =>
  forall n, 0 <= n =>
     iter n (mstep (take m y)) (0, []) = iter n (mstep y) (0, [])
  /\ 0 <= (iter n (mstep y) (0, [])).`1 <= m.
proof.
move=> hm hr; elim/natind => [n hn ge0n|n hn ih _].
- by rewrite !iter0 //= /#.
have [ih1 ih2] := ih hn; have hrn := hr n hn.
rewrite !iterS // ih1.
move: (iter n (mstep y) (0, [])) ih2 hrn => st hst hrst.
rewrite mstep_prefix //; split => //.
rewrite /mstep; case: (csz y st.`1 = 0) => //= hs.
by have := hrst hs; have := csz_ge0 y st.`1; smt().
qed.

lemma iter_prefix_eq (y : bool list) (m n : int) :
  0 <= m => 0 <= n =>
  (forall n, 0 <= n =>
     csz y (iter n (mstep y) (0, [])).`1 <> 0 =>
     (iter n (mstep y) (0, [])).`1 + csz y (iter n (mstep y) (0, [])).`1 <= m) =>
  iter n (mstep (take m y)) (0, []) = iter n (mstep y) (0, []).
proof. by move=> hm hn hr; have [] := iter_prefix y m hm hr n hn. qed.

(* the offsets reached: multiples of 32 before 256                       *)
op vis (o : int) = 0 <= o /\ (o < 256 => 32 %| o).

lemma vis_iter (y : bool list) (n : int) : 0 <= n => vis (iter n (mstep y) (0, [])).`1.
proof.
elim/natind: n => [n hn ge0n|n hn ih _].
- by rewrite iter0 // /vis.
rewrite iterS //; move: (iter n (mstep y) (0, [])) (ih hn) => st.
rewrite /mstep; case: (csz y st.`1 = 0) => //= hs.
move: st.`1 hs => o hs [ho hd].
rewrite /vis; split; 1: by have := csz_ge0 y o; smt().
move=> hlt; have ho256 : o < 256 by have := csz_ge0 y o; smt().
by move: hlt; rewrite /csz ifF 1:/# ho256 /=; smt(dvdzD dvdzz).
qed.

(* a read of the code: inside the buffer, and inside the pattern        *)
lemma csz_read (y : bool list) (o : int) :
  vis o => csz y o <> 0 => o + csz y o <= 544 /\ ccnt y o + csz y o <= 256.
proof.
move=> [ho hd] hs.
have hc : ccnt y o <= o by rewrite /ccnt; smt(count_size size_take_le).
have h224 : o < 256 => o <= 224 by move=> hlt; have /dvdzP [q hq] := hd hlt; smt().
by move: hs; rewrite /csz; smt().
qed.

(* the trace of the 544 first candidates of a stream is that of its     *)
(* pattern                                                              *)
lemma mb_leak_pref (S : bool list) :
  544 <= size S => 256 <= count idfun S =>
  mb_leak (take 544 S) = mb_leak (pref 256 S).
proof.
move=> hs hc.
have h1 : iter 544 (mstep (take 544 S)) (0, []) = iter 544 (mstep S) (0, []).
- apply (iter_prefix_eq S 544 544) => // n hn h.
  by have := csz_read S _ (vis_iter S n hn) h.
have h2 : iter 544 (mstep (pref 256 S)) (0, []) = iter 544 (mstep S) (0, []).
- rewrite (pref_prefix 256 S).
  apply (iter_prefix_eq S (size (pref 256 S)) 544) => //.
  move=> n hn h; have [_ hrd] := csz_read S _ (vis_iter S n hn) h.
  by apply pref_read => //; have := csz_ge0 S (iter n (mstep S) (0, [])).`1; smt().
by rewrite /mb_leak h1 h2.
qed.

(* -------------------------------------------------------------------- *)
(* The rounds                                                           *)

(* the block k of a stream x ++ y ++ z (x of k blocks), in its pattern  *)
lemma segk_round (k : int) (x y z : bool list) :
  0 <= k => size x = 272 * k => size y = 272 =>
  segk k (pref 256 (x ++ (y ++ z)))
  = if count idfun x < 256 then map w32b (pref (256 - count idfun x) y) else [].
proof.
move=> hk hx hy; rewrite /segk.
case: (count idfun x < 256) => hc.
- by rewrite pref_cat_lt // drop_size_cat // -hy pref_take.
rewrite pref_cat_ge 1:/# drop_oversize //.
by have := size_pref 256 x; smt().
qed.

lemma segk_nil (k : int) (p : bool list) : size p <= 272 * k => segk k p = [].
proof. by move=> h; rewrite /segk drop_oversize. qed.

lemma nblocksP (ps : bool list list) (p : bool list) :
  p \in ps => size p <= 272 * nblocks ps.
proof.
elim: ps => //= q ps ih hp; rewrite /nblocks /= -/(nblocks ps).
case: hp => [hpq|hp].
- have := divz_eq (size p + 271) 272; have := modz_cmp (size p + 271) 272 _ => //.
  by rewrite -hpq; smt().
by have := ih hp; smt().
qed.

lemma flatten_map_nil ['a 'b] (f : 'a -> 'b list) (l : 'a list) :
  (forall x, x \in l => f x = []) => flatten (map f l) = [].
proof.
elim: l => //= x l ih h; rewrite flatten_cons h // ih // => y hy.
by apply h; right.
qed.

lemma flatten_range_nil ['a] (f : int -> 'a list) (m n : int) : m <= n =>
  (forall k, m <= k < n => f k = []) =>
  flatten (map f (range 2 n)) = flatten (map f (range 2 m)).
proof.
move=> hmn hf; case: (2 <= m) => h2.
- rewrite (range_cat m 2 n) // map_cat flatten_cat.
  by rewrite (flatten_map_nil f (range m n)) ?cats0 // => k /mem_range; apply hf.
rewrite (range_geq 2 m) 1:/# /= flatten_map_nil // => k /mem_range hk.
by apply hf; smt().
qed.

(* the rounds past the patterns are empty                               *)
lemma lanes_leak_stable (ps : bool list list) (a : int) :
  (forall p, p \in ps => size p <= 272 * a) =>
  flatten (map seg0 ps) ++ flatten (map (fun k => flatten (map (segk k) ps)) (range 2 a))
  = lanes_leak ps.
proof.
move=> ha; rewrite /lanes_leak; congr.
have hnil : forall b k, (forall p, p \in ps => size p <= 272 * b) => b <= k =>
              flatten (map (segk k) ps) = [].
- by move=> b k hb hk; apply flatten_map_nil => p hp; apply segk_nil; smt().
case: (a <= nblocks ps) => h.
- by rewrite (flatten_range_nil _ a (nblocks ps)) // => k hk /=; apply (hnil a) => /#.
rewrite (flatten_range_nil _ (nblocks ps) a) 1:/# // => k hk /=.
by apply (hnil (nblocks ps)); [exact nblocksP | smt()].
qed.

(* -------------------------------------------------------------------- *)
(* The trace of a batch of lanes as a function of their streams         *)

(* the pattern of the stream n                                          *)
op lpat (n : W8.t list) : bool list =
  pref 256 (sbits (shake256_slice n 0 (136 * stream_fuel n))).

(* round k of a lane: one_block on block k of its stream if incomplete  *)
op lane_round (n : W8.t list) (k : int) : leakages =
  if size (sreject (shake256_slice n 0 (136 * k))) < 256
  then map w32b (pref (256 - size (sreject (shake256_slice n 0 (136 * k))))
                      (sbits (shake256_slice n (136 * k) 136)))
  else [].

(* the trace of the l lanes up to round k                               *)
op sp_leak (l : int) (nonce : int -> W8.t list) (k : int) : leakages =
  flatten (map (fun i => mb_leak (sbits (shake256_slice (nonce i) 0 272))) (iota_ 0 l)) ++
  flatten (map (fun j => flatten (map (fun i => lane_round (nonce i) j) (iota_ 0 l)))
               (range 2 k)).

lemma lpatE (n : W8.t list) (m : int) :
  stream_ok n => 0 <= m => 256 <= size (sreject (shake256_slice n 0 m)) =>
  lpat n = pref 256 (sbits (shake256_slice n 0 m)).
proof.
move=> hok hm hc.
have hf := stream_fuelP n (stream_fuel n) hok _; 1: done.
have hf0 : 0 <= stream_fuel n by rewrite /stream_fuel ge0_argmin.
rewrite /lpat; case: (136 * stream_fuel n <= m) => h.
- rewrite (_ : m = 136 * stream_fuel n + (m - 136 * stream_fuel n)) 1:/#.
  by rewrite shake256_slice_cat 1,2:/# sbits_cat pref_cat_ge // count_sbits.
rewrite (_ : 136 * stream_fuel n = m + (136 * stream_fuel n - m)) 1:/#.
by rewrite shake256_slice_cat 1,2:/# sbits_cat pref_cat_ge // count_sbits.
qed.

lemma lane_seg0 (n : W8.t list) (k : int) :
  stream_ok n => 2 <= k => 256 <= size (sreject (shake256_slice n 0 (136 * k))) =>
  mb_leak (sbits (shake256_slice n 0 272)) = seg0 (lpat n).
proof.
move=> hok hk hc; rewrite /seg0 (lpatE n (136 * k)) 1,2:/# //.
have hsplit : shake256_slice n 0 (136 * k)
              = shake256_slice n 0 272 ++ shake256_slice n 272 (136 * k - 272).
- by rewrite -shake256_slice_cat 1,2:/#; congr; ring.
rewrite -mb_leak_pref.
- by rewrite size_sbits size_shake256_slice /#.
- by rewrite count_sbits.
by rewrite hsplit sbits_cat take_size_cat // size_sbits size_shake256_slice.
qed.

lemma lane_segk (n : W8.t list) (k j : int) :
  stream_ok n => 2 <= j < k => 256 <= size (sreject (shake256_slice n 0 (136 * k))) =>
  lane_round n j = segk j (lpat n).
proof.
move=> hok hj hc; rewrite (lpatE n (136 * k)) 1,2:/# //.
rewrite (_ : 136 * k = 136 * j + (136 + (136 * k - 136 * j - 136))) 1:#ring.
rewrite shake256_slice_cat 1,2:/# shake256_slice_cat 1,2:/# /= !sbits_cat segk_round.
- by smt().
- by rewrite size_sbits size_shake256_slice /#.
- by rewrite size_sbits size_shake256_slice.
by rewrite /lane_round count_sbits.
qed.

(* the trace of the lanes, up to a round where all are complete, is the *)
(* function lanes_leak of their patterns                                *)
lemma sp_leak_lanes (l : int) (nonce : int -> W8.t list) (k : int) :
  2 <= k => (forall i, 0 <= i < l => stream_ok (nonce i)) =>
  (forall i, 0 <= i < l => 256 <= size (sreject (shake256_slice (nonce i) 0 (136 * k)))) =>
  sp_leak l nonce k = lanes_leak (map (fun i => lpat (nonce i)) (iota_ 0 l)).
proof.
move=> hk hok hc.
rewrite -(lanes_leak_stable _ k).
- move=> p /mapP [i [/mem_iota hi ->]] /=; rewrite (lpatE (nonce i) (136 * k)) 1..3:/#.
  apply pref_size_le; 1: smt().
  rewrite take_oversize ?size_sbits ?size_shake256_slice 1,2:/#.
  by rewrite count_sbits; smt().
rewrite /sp_leak; congr.
- rewrite -map_comp; congr; apply eq_in_map => i /mem_iota hi /=.
  by rewrite /(\o) (lane_seg0 _ k) /#.
congr; apply eq_in_map => j /mem_range hj /=; congr.
rewrite -map_comp; apply eq_in_map => i /mem_iota hi.
by rewrite /(\o) /= (lane_segk _ k) /#.
qed.

(* ==================================================================== *)
(* The trace of rejection_sample_multiple_blocks                        *)
(* ==================================================================== *)

(* -------------------------------------------------------------------- *)
(* The loop invariant on the trace: the offset o and the trace l are    *)
(* reached by the steps of the code                                     *)
op mb_inv (bs : bool list) (o : int) (l : leakages) =
  exists n, 0 <= n <= o /\ iter n (mstep bs) (0, []) = (o, l).

lemma mb_inv0 (bs : bool list) : mb_inv bs 0 [].
proof. by exists 0; rewrite iter0. qed.

lemma mb_inv_step (bs : bool list) (o : int) (l : leakages) (c : JLeakage.leakage) :
  mb_inv bs o l => csz bs o <> 0 => c = chunk bs o (csz bs o) =>
  mb_inv bs (o + csz bs o) (l ++ [c]).
proof.
move=> [n [hn hit]] hs ->; exists (n + 1); rewrite iterS 1:/# hit /mstep /= hs /=.
by have := csz_ge0 bs o; smt().
qed.

lemma mb_inv_stepE (bs : bool list) (o : int) (l : leakages) (c : JLeakage.leakage) (o' : int) :
  mb_inv bs o l => csz bs o <> 0 => o' = o + csz bs o => c = chunk bs o (csz bs o) =>
  mb_inv bs o' (l ++ [c]).
proof. by move=> h1 h2 -> h3; apply mb_inv_step. qed.

lemma mb_inv_end (bs : bool list) (o : int) (l : leakages) :
  mb_inv bs o l => o <= 544 => csz bs o = 0 => mb_leak bs = l.
proof. by move=> [n [hn hit]] ho h0; apply (mb_leakE bs n o) => /#. qed.

(* the chunks of the four loops of the code                             *)
lemma chunk32E (bs : bool list) (o : int) (w : W64.t) :
  to_uint w = bs2int (take 32 (drop o bs)) => Leak_W64 w = chunk bs o 32.
proof. by move=> h; rewrite /chunk /= -h W64.to_uintK. qed.

lemma chunk8E (bs : bool list) (o : int) (w : W64.t) :
  to_uint w = bs2int (take 8 (drop o bs)) => Leak_W64 w = chunk bs o 8.
proof. by move=> h; rewrite /chunk /= -h W64.to_uintK. qed.

lemma chunk1E (bs : bool list) (o : int) (w : W32.t) :
  to_uint w = b2i (nth false bs o) => Leak_W32 w = chunk bs o 1.
proof. by move=> h; rewrite /chunk /= /w32b -h W32.to_uintK. qed.

lemma ccntS (bs : bool list) (o : int) : 0 <= o < size bs =>
  ccnt bs (o + 1) = ccnt bs o + b2i (nth false bs o).
proof.
move=> ho; rewrite /ccnt (take_nth false) // -cats1 count_cat /=.
by rewrite /idfun /b2i.
qed.

(* -------------------------------------------------------------------- *)
(* The acceptance bits of the buffer                                    *)
op bufbits (b : W8.t Array272.t) : bool list = sbits (Array272.sub b 0 272).

lemma size_bufbits (b : W8.t Array272.t) : size (bufbits b) = 544.
proof. by rewrite /bufbits size_sbits size_sub. qed.

lemma bufbits_win (b : W8.t Array272.t) (off m : int) :
  0 <= off => 0 <= m => off + m <= 272 =>
  take (2 * m) (drop (2 * off) (bufbits b)) = sbits (Array272.sub b off m).
proof.
move=> h0 hm hle; rewrite /bufbits (_ : 272 = off + (m + (272 - off - m))) 1:#ring.
rewrite PA_272_136.sub_cat_272 1,2:/# PA_272_136.sub_cat_272 1,2:/#.
rewrite !sbits_cat /= drop_size_cat; 1: by rewrite size_sbits size_sub /#.
by rewrite take_size_cat // size_sbits size_sub /#.
qed.

lemma bufbits_ccnt (b : W8.t Array272.t) (off : int) : 0 <= off <= 272 =>
  ccnt (bufbits b) (2 * off) = size (sreject (Array272.sub b 0 off)).
proof.
move=> hoff; rewrite /ccnt -count_sbits.
have h := bufbits_win b 0 off _ _ _; 1..3: smt().
by move: h; rewrite /= drop0 => ->.
qed.

lemma bufbits_nth (b : W8.t Array272.t) (ci : int) : 0 <= ci < 544 =>
  nth false (bufbits b) ci = saccept (nth W8.zero (scands (Array272.sub b 0 272)) ci).
proof.
by move=> hci; rewrite /bufbits /sbits (nth_map W8.zero) // size_scands size_sub.
qed.

(* -------------------------------------------------------------------- *)
(* The steps of the code                                                *)
lemma csz_ph1 (bs : bool list) (o : int) : 0 <= o < 256 => csz bs o = 32.
proof. by rewrite /csz /#. qed.

lemma csz_ph2 (bs : bool list) (o : int) :
  256 <= o <= 512 => ccnt bs o <= 224 => csz bs o = 32.
proof. by rewrite /csz /#. qed.

lemma csz_ph3 (bs : bool list) (o : int) :
  256 <= o <= 512 => 224 < ccnt bs o <= 248 => csz bs o = 8.
proof. by rewrite /csz /#. qed.

lemma csz_ph4 (bs : bool list) (o : int) :
  256 <= o < 544 => !(o <= 512 /\ ccnt bs o <= 248) => ccnt bs o < 256 => csz bs o = 1.
proof. by rewrite /csz /#. qed.

lemma csz_end (bs : bool list) (o : int) :
  256 <= o => !(o <= 512 /\ ccnt bs o <= 248) => !(ccnt bs o < 256 /\ o < 544) =>
  csz bs o = 0.
proof. by rewrite /csz /#. qed.

(* -------------------------------------------------------------------- *)
(* The one-block scalar sampler: one 136-byte squeezed block extends    *)
(* the accepted stream, with filled capped at 256                       *)

lemma sreject_stepS136 (S : W8.t list) (a : W8.t Array136.t) (n : int) : 0 <= n =>
  sreject (S ++ Array136.sub a 0 (n + 1))
  = sreject (S ++ Array136.sub a 0 n)
    ++ (halfstep (a.[n] `&` W8.of_int 15) ++ halfstep (a.[n] `>>>` 4)).
proof.
move=> hn.
rewrite (PA_272_136.sub_cat_136 a 0 n 1) // (_ : 0 + n = n) 1:/#.
by rewrite catA sreject_cat 1:dvd1z sub1E_136 sreject1E.
qed.

(* ==================================================================== *)
(* The staged four-lane sampler and the Spoly stream polynomial         *)
(* ==================================================================== *)
hint simplify b2i0, b2i1.

(* -------------------------------------------------------------------- *)
(* losslessness of the sampler's building blocks                        *)
lemma shake256_squeezeblock4x_ll : islossless M.shake256_squeezeblock4x.
proof. by proc; islossless. qed.

lemma shake256_absorb_66_4x_ll : islossless M.shake256_absorb_66_4x.
proof. by proc; islossless. qed.

lemma error_4x____shake256_squeeze_multiple_blocks_4x_ll :
  islossless M.error_4x____shake256_squeeze_multiple_blocks_4x.
proof.
proc; while true (2 - i); last by auto=> /#.
by move=> z; wp; call shake256_squeezeblock4x_ll; auto=> /#.
qed.

lemma error_4x__rejection_sample_one_block_ll :
  islossless M.error_4x__rejection_sample_one_block.
proof.
proc; inline M.error_4x____reduce_coefficient.
while (   to_uint xof_offset <= 136
       /\ (condition_loop => to_uint xof_offset < 136))
      (136 - to_uint xof_offset).
- move=> z; auto=> &hr |> hle hlt hc.
  have h1 : to_uint (xof_offset{hr} + W64.one) = to_uint xof_offset{hr} + 1.
  - by rewrite to_uintD_small /= /#.
  by rewrite !W64.uleE h1 /=; smt().
by auto=> &hr |>; smt().
qed.

lemma error_4x__rejection_sample_multiple_blocks_ll :
  islossless M.error_4x__rejection_sample_multiple_blocks.
proof.
proc; inline M.error_4x____reduce_coefficient M.error_4x____write_out_32_coefficients
  M.error_4x____write_out_8_coefficients M.error_4x____write_out_8_accepted
  M.error_4x____bytestream_to_coefficients.
wp.
(* one candidate per iteration *)
while (   to_uint candidate_index <= 544
       /\ (condition_loop => to_uint candidate_index < 544))
      (544 - to_uint candidate_index).
- move=> z; auto => &hr |> hle hlt hc.
  have h1 : to_uint (candidate_index{hr} + W64.one) = to_uint candidate_index{hr} + 1.
  - by rewrite to_uintD_small /= /#.
  split; last by rewrite h1 /#.
  split; first by rewrite h1 /#.
  by rewrite WE64.slt0_andw (WE64.slt0_sub (candidate_index{hr} + W64.one)) //= ?h1 /#.
wp.
(* 4 bytes per iteration *)
while (   to_uint xof_offset <= 272
       /\ (condition_loop => to_uint xof_offset <= 256))
      (272 - to_uint xof_offset).
- move=> z; auto => &hr |> hle hlt hc.
  have h1 : to_uint (xof_offset{hr} + W64.of_int 4) = to_uint xof_offset{hr} + 4.
  - by rewrite to_uintD_small /= /#.
  split; last by rewrite h1 /#.
  split; first by rewrite h1 /#.
  by rewrite WE64.sge0_orw (WE64.sge0_sub _ (xof_offset{hr} + W64.of_int 4)) //= ?h1 /#.
wp.
(* 16 bytes per iteration *)
while (   to_uint xof_offset <= 272
       /\ (condition_loop => to_uint xof_offset <= 256))
      (272 - to_uint xof_offset).
- move=> z; auto => &hr |> hle hlt hc.
  have h1 : to_uint (xof_offset{hr} + W64.of_int 16) = to_uint xof_offset{hr} + 16.
  - by rewrite to_uintD_small /= /#.
  split; last by rewrite h1 /#.
  split; first by rewrite h1 /#.
  by rewrite WE64.sge0_orw (WE64.sge0_sub _ (xof_offset{hr} + W64.of_int 16)) //= ?h1 /#.
wp.
while (   16 %| to_uint xof_offset /\ to_uint xof_offset <= 128
       /\ (condition_loop => to_uint xof_offset < 128))
      (128 - to_uint xof_offset).
- move=> z; auto => &hr |> hdvd hle hlt hc.
  have h1 : to_uint (xof_offset{hr} + W64.of_int 16) = to_uint xof_offset{hr} + 16.
  - by rewrite to_uintD_small /= /#.
  have h112 : to_uint xof_offset{hr} <= 112.
  - by have := hlt hc; move: hdvd => /dvdzP [q ->] /#.
  split; last by rewrite h1 /#.
  split; first by rewrite h1; smt(dvdzD dvdzz).
  by split; [rewrite h1 /# | rewrite ultE of_uintK].
(* between the loops: a loop that runs has room in the buffer *)
wp; skip => &hr _ /=.
split; first exact dvdz0.
move=> bf0 cl0 off0; split; first by smt().
move=> _ [#] _ hoff0 _; split.
- split; first by smt().
  by rewrite WE64.sge0_orw (WE64.sge0_sub _ off0) //= /#.
move=> bf1 cl1 off1; split; first by smt().
move=> _ [#] hoff1 _; split.
- by rewrite hoff1 /= WE64.sge0_orw (WE64.sge0_sub _ off1) //= /#.
move=> bf2 cl2 off2; split; first by smt().
move=> _ [#] hoff2 _.
have hsh : to_uint (off2 `<<` W8.one) = 2 * to_uint off2.
- by rewrite /(`<<`) /= WE64.to_uint_shl_small //= /#.
split; last by smt().
split; first by rewrite hsh /#.
by rewrite WE64.slt0_andw (WE64.slt0_sub (off2 `<<` W8.one)) //= ?hsh /#.
qed.

hint solve 0 lossless : shake256_squeezeblock4x_ll error_4x__rejection_sample_one_block_ll.

(* -------------------------------------------------------------------- *)
(* the error polynomial: the first 256 accepted candidates of the     *)
(* lane's XOF stream                                                    *)
op Spoly (rho' : W8.t Array64.t) (sep : W16.t) : wpoly =
  rpoly (to_list rho' ++ W2u8.to_list sep).

lemma SpolyP (rho' : W8.t Array64.t) (sep : W16.t) (m j : int) :
  0 <= m =>
  256 <= size (sreject (shake256_slice
                 (to_list rho' ++ W2u8.to_list sep) 0 m)) =>
  0 <= j < 256 =>
  (Spoly rho' sep).[j]
  = nth W32.zero
      (sreject (shake256_slice (to_list rho' ++ W2u8.to_list sep) 0 m)) j.
proof. by move=> *; rewrite /Spoly (rpolyP W32.zero _ m). qed.

(* -------------------------------------------------------------------- *)
(* Termination of the four-lane sampler (as in Aexpand): the loop       *)
(* variant is [K - kmax], kmax the largest block count <= K consistent  *)
(* with the state                                                       *)
op s_stop (fs : W64.t list) : W64.t =
  W64.of_int (b2i (!has (fun (w : W64.t) => w \ult W64.of_int 256) fs)).

(* the lanes sampled when [polynomials = n]: the fourth one only when   *)
(* n = 4, its polynomial being discarded otherwise                      *)
op nlanes (n : int) = if n = 4 then 4 else 3.

lemma nlanesE (n : int) : nlanes n = 3 \/ nlanes n = 4.
proof. by rewrite /nlanes /#. qed.

(* the stop flag of the code: the fourth lane counts only when n = 4    *)
lemma s_stop_nlanes (n : int) (f0 f1 f2 f3 : W64.t) :
  s_stop (take (nlanes n) [f0; f1; f2; f3])
  = if f0 \ult W64.of_int 256 then W64.zero
    else if f1 \ult W64.of_int 256 then W64.zero
    else if f2 \ult W64.of_int 256 then W64.zero
    else if n = 4 /\ f3 \ult W64.of_int 256 then W64.zero
    else W64.one.
proof. by rewrite /s_stop /nlanes; case: (n = 4) => _ /=; smt(). qed.

(* the stop flag set, every lane counted is full                        *)
lemma s_stop_full (l : int) (fs : W64.t list) (i : int) :
  0 <= i < l => l <= size fs =>
  s_stop (take l fs) = W64.one =>
  256 <= to_uint (nth witness fs i).
proof.
move=> rgi hl; rewrite /s_stop.
case: (has (fun (w : W64.t) => w \ult W64.of_int 256) (take l fs)) => /= hhas.
- by move/(congr1 W64.to_uint).
move/hasPn: hhas => /(_ (nth witness fs i) _).
- by rewrite -(nth_take witness l) 1,2:/#; apply mem_nth; rewrite size_take /#.
by rewrite /= ultE of_uintK /= => /lezNgt.
qed.

(* the first l lanes, staged as lanes_ok                                 *)
op slanesL (l : int) (data : W8.t list Array4.t) (k j : int)
           (ps : wpoly list) (fs : W64.t list) =
  forall i, 0 <= i < l =>
    sreject_ok data.[i] (136 * (k + b2i (i < j)))
      (nth witness ps i) (to_uint (nth witness fs i)).

lemma slanesLP (l : int) (data : W8.t list Array4.t) (k j : int) p0 p1 p2 p3 f0 f1 f2 f3 :
  l <= 4 =>
  sreject_ok data.[0] (136 * (k + b2i (0 < j))) p0 (to_uint f0) =>
  sreject_ok data.[1] (136 * (k + b2i (1 < j))) p1 (to_uint f1) =>
  sreject_ok data.[2] (136 * (k + b2i (2 < j))) p2 (to_uint f2) =>
  (3 < l => sreject_ok data.[3] (136 * (k + b2i (3 < j))) p3 (to_uint f3)) =>
  slanesL l data k j [p0; p1; p2; p3] [f0; f1; f2; f3].
proof.
move=> hl h0 h1 h2 h3 i rgi.
have [->>|[->>|[->>|->>]]] //=: i = 0 \/ i = 1 \/ i = 2 \/ i = 3 by smt().
by apply h3 => /#.
qed.

lemma slanesL_advance_full (l : int) (data : W8.t list Array4.t) (k j : int) ps fs :
  0 <= k => 0 <= j < l => l <= 4 =>
  slanesL l data k j ps fs =>
  to_uint (nth witness fs j) = 256 =>
  slanesL l data k (j + 1) ps fs.
proof.
move=> hk rgj hl hln hfull i rgi; case: (i = j) => [->>|ne_ij]; last first.
- by rewrite (_ : b2i (i < j + 1) = b2i (i < j)) 1:/#; apply hln.
move: (hln j rgj); rewrite hfull (_ : b2i (j < j) = 0) 1:/# (_ : b2i (j < j + 1) = 1) 1:/# /=.
rewrite (_ : 136 * (k + 1) = 136 * k + 136) 1:#ring.
by move=> h; apply sreject_ok_full => //; smt().
qed.

(* the fourth lane, not sampled, does not stage                          *)
lemma slanesL_skip (data : W8.t list Array4.t) (k : int) ps fs :
  slanesL 3 data k 3 ps fs => slanesL 3 data k 4 ps fs.
proof.
move=> hln i rgi; move: (hln i rgi).
by rewrite (_ : b2i (i < 3) = 1) 1:/# (_ : b2i (i < 4) = 1) 1:/#.
qed.

lemma slanesL_wrap (l : int) (data : W8.t list Array4.t) (k : int) ps fs :
  l <= 4 => slanesL l data k 4 ps fs => slanesL l data (k + 1) 0 ps fs.
proof.
move=> hl hln i rgi; move: (hln i rgi).
by rewrite (_ : b2i (i < 4) = 1) 1:/# (_ : b2i (i < 0) = 0) 1:/# /#.
qed.

(* the sampling-loop invariant after k squeezed blocks, on l lanes      *)
op s_inv (l : int) (nonce : int -> W8.t list) (k : int) (st : sha3x4)
         (ps : wpoly list) (fs : W64.t list) =
     st \sha3for Array4.init (mk_read (136 * k) \o nonce)
  /\ (forall i, 0 <= i < l =>
        let p = nth witness ps i in
        let f = nth witness fs i in
        sreject_ok (Array4.init nonce).[i] (136 * k) p (to_uint f)).

(* past every lane's fuel, all lanes are full and the loop stops *)
lemma s_inv_full (l : int) (nonce : int -> W8.t list) (k : int) st (ps : wpoly list)
  (f0 f1 f2 f3 : W64.t) :
  l = 3 \/ l = 4 =>
  (forall i, 0 <= i < 4 => stream_ok (nonce i)) =>
  (forall i, 0 <= i < 4 => stream_fuel (nonce i) <= k) =>
  s_inv l nonce k st ps [f0; f1; f2; f3] =>
  s_stop (take l [f0; f1; f2; f3]) = W64.one.
proof.
move=> hl hok hfuel [_ hinv].
have hall : forall i, 0 <= i < l => 256 <= to_uint (nth witness [f0; f1; f2; f3] i).
- move=> i rgi; have [_ hf] := hinv i rgi; rewrite /= in hf.
  rewrite hf Array4.initiE 1:/# /=.
  by have := stream_fuelP (nonce i) k (hok i _) (hfuel i _); smt().
case: hl => ->> /=.
- move: (hall 0 _) (hall 1 _) (hall 2 _) => //=.
  by rewrite /s_stop /= !W64.ultE /= => 3?; rewrite !ltzNge /#.
move: (hall 0 _) (hall 1 _) (hall 2 _) (hall 3 _) => //=.
by rewrite /s_stop /= !W64.ultE /= => 4?; rewrite !ltzNge /#.
qed.

(* ==================================================================== *)
(* The link with the specification                                      *)
(* ==================================================================== *)

(* -------------------------------------------------------------------- *)
(* the coefficient of an accepted candidate, and its range             *)
lemma sredE (c : W8.t) :
  to_uint (sred c) = if Eta = 2 then to_uint c %% 5 else to_uint c.
proof. by rewrite /sred; case: (Eta = 2) => //= _; rewrite WE8.to_uintUM. qed.

lemma sred_rng (c : W8.t) : saccept c => 0 <= to_uint (sred c) <= 2 * Eta.
proof.
rewrite /saccept rej_boundE sredE; have := W8.to_uint_cmp c.
by have [] -> /= := Eta_cases; smt().
qed.

lemma to_sint_scoeff (c : W8.t) : saccept c => to_sint (scoeff c) = Eta - to_uint (sred c).
proof.
move=> /sred_rng h; rewrite /scoeff /zeroextu32.
by rewrite -W32.of_intN -W32.of_intD W32.to_sintK_small //; smt(Eta_cases).
qed.

(* a code candidate is the spec's CoeffFromHalfByte                     *)
lemma halfstep_specE (c : W8.t) :
  to_uint c < 16 =>
  map W32.to_sint (halfstep c) = pmap idfun [CoeffFromHalfByte (to_uint c)].
proof.
move=> hc; rewrite /CoeffFromHalfByte.
case: (saccept c) => hacc /=.
- rewrite to_sint_scoeff // sredE; move: hacc; rewrite /saccept rej_boundE.
  by have [] -> /= := Eta_cases => -> /=.
by move: hacc; rewrite /saccept rej_boundE; have [] -> /= := Eta_cases => -> /=.
qed.

(* one byte, low nibble first, as Alg. 31 reads it                      *)
lemma sreject1_specE (b : W8.t) :
  map W32.to_sint (sreject [b])
  = pmap idfun [CoeffFromHalfByte (to_uint b %% 16); CoeffFromHalfByte (to_uint b %/ 16)].
proof.
have hlo : to_uint (b `&` W8.of_int 15) = to_uint b %% 16.
- by rewrite (W8.to_uint_and_mod 4).
have hhi : to_uint (b `>>>` 4) = to_uint b %/ 16.
- by rewrite W8.to_uint_shr.
have /= hb := W8.to_uint_cmp b.
rewrite sreject1E map_cat !halfstep_specE ?hlo ?hhi.
- smt(modz_cmp).
- smt().
by rewrite -pmap_cat.
qed.

(* the code's accepted stream is the spec's accepted list               *)
lemma sreject_specE (rho : Bytes66.t) (t : int) : 0 <= t =>
  map W32.to_sint (sreject (shake256_slice (Bytes66.to_list rho) 0 t))
  = bounded_accepted rho t.
proof.
elim: t => [|t ge0t ih].
- by rewrite /bounded_accepted /shake256_slice /Xof.slice mkseq0 /= iota0.
rewrite bounded_acceptedS // -ih sreject_slice_block 1,2:// 1:dvd1z map_cat; congr.
have -> : shake256_slice (Bytes66.to_list rho) t 1
          = [nth witness (SHAKE256 (Bytes66.to_list rho) (t + 1)) t].
- by rewrite /shake256_slice /Xof.slice mkseq1 /= /shake256_xof.
by rewrite sreject1_specE /bounded_cands.
qed.

(* -------------------------------------------------------------------- *)
(* termination: the code criterion follows from the spec's              *)
lemma stream_ok_spec (n : W8.t list) : size n = 66 => stream_ok n.
proof.
move=> szn; have [t [ge0t hsz]] := rejBounded_terminates (Bytes66.of_list n).
exists t; split=> //.
have [l ->] := sreject_slice_prefix n t (136 * t) _; 1: smt().
move: hsz; rewrite -sreject_specE // Bytes66.of_listK // size_map size_cat.
smt(size_ge0).
qed.

lemma stream_ok_all (rho_ : W8.t Array64.t) (ds : W16.t) :
  stream_ok (to_list rho_ ++ W2u8.to_list ds).
proof. by apply stream_ok_spec; rewrite size_cat Array64.size_to_list W2u8.size_to_list. qed.

(* -------------------------------------------------------------------- *)
(* the stream polynomial is the spec's RejBoundedPoly                   *)
lemma Spoly_specE (rho_ : W8.t Array64.t) (sep : W16.t) :
  lifts_wpoly (Spoly rho_ sep)
  = rejBoundedPoly (Bytes66.of_list (to_list rho_ ++ W2u8.to_list sep)).
proof.
pose nc := to_list rho_ ++ W2u8.to_list sep.
pose s := Bytes66.of_list nc.
have szn : size nc = 66 by rewrite /nc size_cat Array64.size_to_list W2u8.size_to_list.
have hn : Bytes66.to_list s = nc by rewrite /s Bytes66.of_listK.
pose p := fun t => 256 <= size (bounded_accepted s t).
have [t0 [ge0t0 ht0]] := rejBounded_terminates s.
have hf : p (rejBounded_fuel s) by apply (argminP idfun p t0).
have ge0f : 0 <= rejBounded_fuel s by rewrite /rejBounded_fuel ge0_argmin.
have hsz : 256 <= size (sreject (shake256_slice nc 0 (rejBounded_fuel s))).
- by move: hf; rewrite /p -sreject_specE // hn size_map.
apply Array256.ext_eq => j rgj.
rewrite /lifts_wpoly Array256.mapiE // (SpolyP rho_ sep (rejBounded_fuel s) j) //.
rewrite /rejBoundedPoly Array256.initiE // -sreject_specE // hn.
by rewrite /= (nth_map W32.zero) 1:/#.
qed.

(* its coefficients lie in [-eta, eta]                                  *)
lemma Spoly_srng (rho_ : W8.t Array64.t) (sep : W16.t) : wpoly_srng Eta Eta (Spoly rho_ sep).
proof.
pose nc := to_list rho_ ++ W2u8.to_list sep.
have szn : size nc = 66 by rewrite /nc size_cat Array64.size_to_list W2u8.size_to_list.
have [k [ge0k hk]] := stream_ok_spec nc szn.
rewrite /wpoly_srng Array256.allP => i rgi /=.
rewrite (SpolyP rho_ sep (136 * k) i) 1:/# // -/nc.
have : nth W32.zero (sreject (shake256_slice nc 0 (136 * k))) i
       \in sreject (shake256_slice nc 0 (136 * k)) by apply mem_nth => /#.
move: (nth W32.zero _ i) => w.
rewrite srejectE => /mapP [c [/mem_filter [hc _] ->]].
by rewrite to_sint_scoeff //; have := sred_rng c hc; smt().
qed.

(* ==================================================================== *)
(* The trace of rejection_sample_one_block                              *)
(* ==================================================================== *)

lemma sbits_byte (b : W8.t) :
  sbits [b] = [saccept (b `&` W8.of_int 15); saccept (b `>>>` 4)].
proof. by rewrite /sbits /scands /= flatten_cons flatten_nil cats0 /nibbles. qed.

lemma sbits_sub136S (a : W8.t Array136.t) (k : int) : 0 <= k =>
  sbits (Array136.sub a 0 (k + 1))
  = sbits (Array136.sub a 0 k) ++ [saccept (a.[k] `&` W8.of_int 15); saccept (a.[k] `>>>` 4)].
proof.
move=> hk; rewrite PA_272_136.sub_cat_136 // sbits_cat /=.
by rewrite sub1E_136 sbits_byte.
qed.

lemma pref_byte (k : int) (x : bool list) (lo hi : bool) : count idfun x < k =>
  pref k (x ++ [lo; hi]) = x ++ lo :: (if count idfun x + b2i lo < k then [hi] else []).
proof.
move=> hk; rewrite pref_cat_lt //= ifF 1:/# /=.
by rewrite (_ : (k - count idfun x - b2i lo <= 0) = !(count idfun x + b2i lo < k)) 1:/#; smt().
qed.

(* the declassified acceptance bit of a candidate                       *)
lemma leak_acceptE (z : W8.t) : to_uint z < 16 =>
  Leak_W32 ((zeroextu32 z - W32.of_int rej_bound) `>>` W8.of_int 31) = w32b (saccept z).
proof. by move=> hz; rewrite /w32b -(accepted_bitE z hz) to_uint_zeroextu64 W32.to_uintK. qed.

(* -------------------------------------------------------------------- *)
(* A round of a lane: one_block on block k if the lane is incomplete    *)
lemma lane_round_step (n : W8.t list) (k : int) (f : W64.t) (blk : W8.t Array136.t) :
  0 <= k => to_uint f = min 256 (size (sreject (shake256_slice n 0 (136 * k)))) =>
  Array136.to_list blk = shake256_slice n (136 * k) 136 =>
     (to_uint f < 256 =>
        map w32b (pref (256 - to_uint f) (sbits (Array136.to_list blk))) = lane_round n k
     /\ min 256 (to_uint f + count idfun (sbits (Array136.to_list blk)))
        = min 256 (size (sreject (shake256_slice n 0 (136 * (k + 1))))))
  /\ (!(to_uint f < 256) =>
        lane_round n k = []
     /\ to_uint f = min 256 (size (sreject (shake256_slice n 0 (136 * (k + 1)))))).
proof.
move=> hk hf hb.
have hcat : shake256_slice n 0 (136 * (k + 1))
            = shake256_slice n 0 (136 * k) ++ shake256_slice n (136 * k) 136.
- by rewrite (_ : 136 * (k + 1) = 136 * k + 136) 1:#ring shake256_slice_cat 1,2:/#.
rewrite hcat -count_sbits sbits_cat count_cat !count_sbits -hb /lane_round -hb.
split => hlt.
- by rewrite ifT 1:/# (_ : to_uint f = size (sreject (shake256_slice n 0 (136 * k)))) 1:/#.
by rewrite ifF 1:/# /=; smt(size_ge0).
qed.

lemma sp_leakS (l : int) (nonce : int -> W8.t list) (k : int) : 2 <= k =>
  sp_leak l nonce (k + 1)
  = sp_leak l nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 l)).
proof.
by move=> hk; rewrite /sp_leak rangeSr // map_rcons flatten_rcons catA.
qed.

lemma sp_leak2 (l : int) (nonce : int -> W8.t list) :
  sp_leak l nonce 2
  = flatten (map (fun i => mb_leak (sbits (shake256_slice (nonce i) 0 272))) (iota_ 0 l)).
proof.
by rewrite /sp_leak range_geq // cats0.
qed.

lemma flatten_iotaS ['a] (f : int -> 'a list) (j : int) : 0 <= j =>
  flatten (map f (iota_ 0 (j + 1))) = flatten (map f (iota_ 0 j)) ++ f j.
proof.
by move=> hj; rewrite iotaSr // map_rcons flatten_rcons.
qed.

(* -------------------------------------------------------------------- *)
(* rejection_sample_multiple_blocks: the samples written (svsampled,    *)
(* filled_ok) and the trace (mb_inv) together                           *)
lemma error_4x__rejection_sample_multiple_blocksP (buf : W8.t Array272.t) :
  hoare [ M.error_4x__rejection_sample_multiple_blocks : randombytes = buf ==>
       res.`1 = mb_leak (bufbits buf)
    /\ agree res.`2 0 (sreject (Array272.sub buf 0 272))
    /\ to_uint res.`3 = min 256 (size (sreject (Array272.sub buf 0 272))) ].
proof.
proc => /=.
(* the reduction modulo 5, for Eta = 2, as one assignment *)
proc change ^while{4}.^if : { coefficient <- sred32 coefficient; }.
- by inline *; if{1}; auto => /> &2 h; rewrite /sred32 h.
seq 13 : (
     randombytes = buf
  /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
               else error_4x__ERROR_COEFFICIENTS_ETA4)
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
  /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
  /\ bytes_filled = W64.zero /\ xof_offset = W64.zero /\ leak = []).
- by auto => &hr |>; rewrite !truncateu8_bcastE.
(* the first 8 blocks *)
seq 2 : (
     randombytes = buf
  /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
               else error_4x__ERROR_COEFFICIENTS_ETA4)
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
  /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
  /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
  /\ to_uint xof_offset = 128
  /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak).
- while (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ 16 %| to_uint xof_offset /\ to_uint xof_offset <= 128
    /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak
    /\ condition_loop = (xof_offset \ult W64.of_int 128)); last first.
  - auto => &hr |>; rewrite /svsampled /=.
    split; 1: by rewrite !dvdz0 /=; exact mb_inv0.
    by move=> bf cl e l off _ _ _ hle _; rewrite ultE of_uintK /= /#.
  exlim xof_offset, leak => off0 l0.
  seq 3 : (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ 16 %| to_uint off0 /\ to_uint off0 < 128 /\ xof_offset = off0
    /\ mb_inv (bufbits buf) (2 * to_uint off0) l0 /\ leak = l0
    /\ candidates = W32u8.pack32 (scands (Array272.sub buf (to_uint off0) 16))).
  - wp; ecall (error_4x____bytestream_to_coefficientsP (W16u8.pack16 (Array272.sub buf (to_uint off0) 16))).
    auto=> &hr |> hsv hdvd hle hinv; rewrite ultE of_uintK /= => hlt.
    split; 1: by rewrite WArray272_get128E 1:#smt:(W64.to_uint_cmp) sub16E_272 /= /#.
    by move=> _; rewrite /= sub16E_272.
  seq 5 : (#{/~{leak}}pre
    /\ leak = l0 ++ [Leak_W64 good_overall]
    /\ to_uint good_overall
         = bs2int (map saccept (scands (Array272.sub buf (to_uint off0) 16)))
    /\ coefficients
         = W32u8.pack32 (map cbyte (scands (Array272.sub buf (to_uint off0) 16)))).
  - wp; skip => &hr hpre.
    have [#] hb hv hs hbd hnm hsv hdvd hlt hx hinv hl hc := hpre.
    split; 1: by [].
    rewrite /SLH64.protect_64 hl hv hbd hc; split; 1: done.
    split.
    - by rewrite sub16E_272 movemask_scands16E.
    by rewrite cbyte_lookupE ?size_scands ?size_sub // => z /scands_nib.
  exlim error, bytes_filled, good_overall, coefficients => p0 bf0 go0 co0.
  wp; ecall (write_out_blockP p0 buf (to_uint off0) bf0 go0 co0).
  skip => &hr [#] 4!-> [#] hb hv hs hbd hnm hsv hdvd hlt hx hinv hc hl hgo hco.
  have @/svsampled [#] hoffle hdvd4 hbfle hsz hag := hsv.
  have hsub := size_sreject_sub buf (to_uint off0) _; first by smt(W64.to_uint_cmp).
  have hoffD : to_uint (off0 + W64.of_int 16) = to_uint off0 + 16.
  - by rewrite (to_uintD_small16 off0 16) // /#.
  move: hoffle hdvd4 hsz hag; rewrite hx => hoffle hdvd4 hsz hag.
  have hle112 : to_uint off0 <= 112 by move: hdvd hlt => /dvdzP [q ->] /#.
  split; first by rewrite /= hs hco hgo hag hdvd4 /=; smt(W64.to_uint_cmp).
  move=> _ result [#] h1 h2 h3 h4 h5 /=.
  rewrite hoffD hb hs hbd hnm h1 h2 h3 h4 h5 /=; split; first exact hv.
  split; 1: smt(dvdzD dvdzz).
  split; 1: smt().
  rewrite hl (_ : 2 * (to_uint off0 + 16) = 2 * to_uint off0 + 32) 1:#ring.
  apply (mb_inv_stepE _ (2 * to_uint off0)) => //; rewrite csz_ph1 1:#smt:(W64.to_uint_cmp) //.
  have /= hw := bufbits_win buf (to_uint off0) 16 _ _ _; 1..3: smt(W64.to_uint_cmp).
  by apply chunk32E; rewrite hgo hw.
(* whole blocks while 32 more coefficients fit *)
seq 8 : (
     randombytes = buf
  /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
               else error_4x__ERROR_COEFFICIENTS_ETA4)
  /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
  /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
  /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
  /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
  /\ 128 <= to_uint xof_offset /\ 16 %| to_uint xof_offset
  /\ !(to_uint bytes_filled <= 896 /\ to_uint xof_offset <= 256)
  /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak).
- while (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ 128 <= to_uint xof_offset /\ 16 %| to_uint xof_offset
    /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak
    /\ condition_loop = (to_uint bytes_filled <= 896 /\ to_uint xof_offset <= 256)
  ); last first.
  - wp; skip => &hr [#] hb hv hs hbd hnm hsv h128 hinv /=.
    have @/svsampled [#] h1 h2 h3 h4 h5 := hsv.
    rewrite WE64.sge0_orw !WE64.sge0_sub //=; 1,2: smt(W64.to_uint_cmp).
    split.
    - by rewrite hb hs hbd hnm h1 h2 h3 h4 h5 hinv h128 /=; split; [exact hv | smt()].
    by move=> bf cl e l off hn /> *.
  exlim xof_offset, leak => off0 l0.
  seq 3 : (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ to_uint bytes_filled <= 896 /\ 128 <= to_uint off0 <= 256 /\ 16 %| to_uint off0
    /\ xof_offset = off0
    /\ mb_inv (bufbits buf) (2 * to_uint off0) l0 /\ leak = l0
    /\ candidates = W32u8.pack32 (scands (Array272.sub buf (to_uint off0) 16))).
  - wp; ecall (error_4x____bytestream_to_coefficientsP (W16u8.pack16 (Array272.sub buf (to_uint off0) 16))).
    auto=> &hr |> hsv h128 hdvd hinv hbf hle.
    split; 1: by rewrite WArray272_get128E 1:#smt:(W64.to_uint_cmp) sub16E_272 /= /#.
    by move=> _; rewrite /= sub16E_272.
  seq 5 : (#{/~{leak}}pre
    /\ leak = l0 ++ [Leak_W64 good_overall]
    /\ to_uint good_overall
         = bs2int (map saccept (scands (Array272.sub buf (to_uint off0) 16)))
    /\ coefficients
         = W32u8.pack32 (map cbyte (scands (Array272.sub buf (to_uint off0) 16)))).
  - wp; skip => &hr hpre.
    have [#] hb hv hs hbd hnm hsv hbf h128 h256 hdvd hx hinv hl hc := hpre.
    split; 1: by [].
    rewrite /SLH64.protect_64 hl hv hbd hc; split; 1: done.
    split.
    - by rewrite sub16E_272 movemask_scands16E.
    by rewrite cbyte_lookupE ?size_scands ?size_sub // => z /scands_nib.
  exlim error, bytes_filled, good_overall, coefficients => p0 bf0 go0 co0.
  wp; ecall (write_out_blockP p0 buf (to_uint off0) bf0 go0 co0).
  skip => &hr [#] 4!-> [#] hb hv hs hbd hnm hsv hbf h128 h256 hdvd hx hinv hc hl hgo hco.
  have @/svsampled [#] hoffle hdvd4 hbfle hsz hag := hsv.
  have hoffD : to_uint (off0 + W64.of_int 16) = to_uint off0 + 16.
  - by rewrite (to_uintD_small16 off0 16) // /#.
  move: hoffle hdvd4 hsz hag; rewrite hx => hoffle hdvd4 hsz hag.
  split; first by rewrite /= hs hco hgo hag hdvd4 /=; smt(W64.to_uint_cmp).
  move=> _ result [#] h1 h2 h3 h4 h5 /=.
  rewrite hoffD hb hs hbd hnm h1 h2 h3 h4 h5 /=; split; first exact hv.
  split; 1: smt().
  split; 1: smt(dvdzD dvdzz).
  split; last by rewrite WE64.sge0_orw !WE64.sge0_sub //= ?hoffD; smt(W64.to_uint_cmp).
  rewrite hl (_ : 2 * (to_uint off0 + 16) = 2 * to_uint off0 + 32) 1:#ring.
  have hcc := bufbits_ccnt buf (to_uint off0) _; 1: smt().
  apply (mb_inv_stepE _ (2 * to_uint off0)) => //; rewrite csz_ph2 1,2:/# //.
  have /= hw := bufbits_win buf (to_uint off0) 16 _ _ _; 1..3: smt(W64.to_uint_cmp).
  by apply chunk32E; rewrite hgo hw.
(* groups of 8 candidates while 8 more coefficients fit *)
seq 8 : (
     randombytes = buf
  /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
  /\ 128 <= to_uint xof_offset
  /\ !(to_uint bytes_filled <= 992 /\ to_uint xof_offset <= 256)
  /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak).
- while (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ 128 <= to_uint xof_offset
    /\ !(to_uint bytes_filled <= 896 /\ to_uint xof_offset <= 256)
    /\ mb_inv (bufbits buf) (2 * to_uint xof_offset) leak
    /\ condition_loop = (to_uint bytes_filled <= 992 /\ to_uint xof_offset <= 256)
  ); last first.
  - wp; skip => &hr [#] hb hv hs hbd hnm hsv h128 hdvd h896 hinv /=.
    have @/svsampled [#] h1 h2 h3 h4 h5 := hsv.
    by rewrite WE64.sge0_orw !WE64.sge0_sub //=; 1,2: smt(W64.to_uint_cmp).
  exlim xof_offset, leak => off0 l0.
  seq 3 : (
       randombytes = buf
    /\ values = (if Eta = 2 then error_4x__ERROR_COEFFICIENTS_ETA2
                 else error_4x__ERROR_COEFFICIENTS_ETA4)
    /\ shuffle_table_pointer = cOMPACTION_INDEX_TABLE
    /\ bound = VPBROADCAST_32u8 (W8.of_int rej_bound)
    /\ nibble_mask = VPBROADCAST_32u8 (W8.of_int 15)
    /\ svsampled buf error (to_uint bytes_filled) (to_uint xof_offset)
    /\ to_uint bytes_filled <= 992 /\ 128 <= to_uint off0 <= 256
    /\ !(to_uint bytes_filled <= 896 /\ to_uint xof_offset <= 256)
    /\ xof_offset = off0
    /\ mb_inv (bufbits buf) (2 * to_uint off0) l0 /\ leak = l0
    /\ candidates = W32u8.pack32 (scands (Array272.sub buf (to_uint off0) 16))).
  - wp; ecall (error_4x____bytestream_to_coefficientsP (W16u8.pack16 (Array272.sub buf (to_uint off0) 16))).
    auto=> &hr |> hsv h128 h896 hinv hbf hle.
    split; 1: by rewrite WArray272_get128E 1:#smt:(W64.to_uint_cmp) sub16E_272 /= /#.
    by move=> _; rewrite /= sub16E_272.
  seq 7 : (#{/~{leak}}pre
    /\ leak = l0 ++ [Leak_W64 good]
    /\ to_uint good
         = bs2int (take 8 (map saccept (scands (Array272.sub buf (to_uint off0) 16))))
    /\ coefficient_block
         = VEXTRACTI128
             (W32u8.pack32 (map cbyte (scands (Array272.sub buf (to_uint off0) 16))))
             W8.zero).
  - wp; skip => &hr hpre.
    have [#] hb hv hs hbd hnm hsv hbf h128 h256 h896 hx hinv hl hc := hpre.
    split; 1: by [].
    rewrite /SLH64.protect_64 hl hv hbd hc; split; 1: done.
    split.
    - rewrite W8u8.zeroext_truncateu8_and /=.
      rewrite (and255_bs2int _ (map saccept (scands (Array272.sub buf (to_uint off0) 16)))) //.
      by rewrite sub16E_272 movemask_scands16E.
    by rewrite cbyte_lookupE ?size_scands ?size_sub // => z /scands_nib.
  exlim error, bytes_filled, good, coefficient_block => p0 bf0 g0 cb0.
  wp; ecall (write_out_acceptedP p0 buf (to_uint off0) bf0 g0 cb0).
  skip => &hr [#] 4!-> [#] hb hv hs hbd hnm hsv hbf h128 h256 h896 hx hinv hc hl hg hcb.
  have @/svsampled [#] hoffle hdvd4 hbfle hsz hag := hsv.
  have hoffD : to_uint (off0 + W64.of_int 4) = to_uint off0 + 4.
  - by rewrite (to_uintD_small16 off0 4) // /#.
  move: hoffle hdvd4 hsz hag h896; rewrite hx => hoffle hdvd4 hsz hag h896.
  split.
  - rewrite /= hs hag hdvd4 hbf /=; split; first by smt(W64.to_uint_cmp).
    rewrite hcb hg !sub4E_272 !sub16E_272 scands16E /scands /= /nibbles /=.
    rewrite /flatten /= VEXTRACTI128_0_pack32E /=.
    by split; [smt() | exact hsz].
  move=> _ result [#] h1 h2 h3 h4 h5 h6 /=.
  rewrite hoffD hb hs hbd hnm h1 h2 h3 h4 h5 /=; split; first exact hv.
  have hmono : size (sreject (Array272.sub buf 0 (to_uint off0)))
               <= size (sreject (Array272.sub buf 0 (to_uint off0 + 4))).
  - by rewrite sreject_window4 1,2:#smt:(W64.to_uint_cmp) size_cat; smt(size_ge0).
  split; 1: smt().
  split; 1: smt().
  split; last by rewrite WE64.sge0_orw !WE64.sge0_sub //= ?hoffD; smt(W64.to_uint_cmp).
  rewrite hl (_ : 2 * (to_uint off0 + 4) = 2 * to_uint off0 + 8) 1:#ring.
  have hcc := bufbits_ccnt buf (to_uint off0) _; 1: smt().
  apply (mb_inv_stepE _ (2 * to_uint off0)) => //; rewrite csz_ph3 1,2:/# //.
  have /= hw := bufbits_win buf (to_uint off0) 16 _ _ _; 1..3: smt(W64.to_uint_cmp).
  apply chunk8E; rewrite hg -/(sbits _) -hw take_take //.
(* one candidate at a time while coefficients are missing *)
seq 11 : (
     randombytes = buf
  /\ 256 <= to_uint candidate_index <= 544
  /\ filled_ok error (nsamp buf (to_uint candidate_index)) (to_uint filled)
  /\ to_uint filled = ccnt (bufbits buf) (to_uint candidate_index)
  /\ !(to_uint candidate_index <= 512 /\ to_uint filled <= 248)
  /\ mb_inv (bufbits buf) (to_uint candidate_index) leak
  /\ condition_loop = (to_uint filled < 256 /\ to_uint candidate_index < 544)).
- wp; skip => &hr [#] hb hsv h128 h992 hinv /=; have @/svsampled [#] h1 h2 h3 h4 h5 := hsv.
  have hci : to_uint (xof_offset{hr} `<<` W8.one) = 2 * to_uint xof_offset{hr}.
  - by rewrite /(`<<`) /= WE64.to_uint_shl_small //=; smt(W64.to_uint_cmp).
  have hfl : to_uint (bytes_filled{hr} `>>` W8.of_int 2) = to_uint bytes_filled{hr} %/ 4.
  - by rewrite to_uint_shr2.
  have hcc := bufbits_ccnt buf (to_uint xof_offset{hr}) _; 1: smt(W64.to_uint_cmp).
  rewrite hb WE64.slt0_andw !WE64.slt0_sub //= ?hci ?hfl; 1,2: smt(W64.to_uint_cmp).
  rewrite nsamp_bytes 1:#smt:(W64.to_uint_cmp) /filled_ok h5 /=.
  by smt().
wp; while (
     randombytes = buf
  /\ 256 <= to_uint candidate_index <= 544
  /\ filled_ok error (nsamp buf (to_uint candidate_index)) (to_uint filled)
  /\ to_uint filled = ccnt (bufbits buf) (to_uint candidate_index)
  /\ !(to_uint candidate_index <= 512 /\ to_uint filled <= 248)
  /\ mb_inv (bufbits buf) (to_uint candidate_index) leak
  /\ condition_loop = (to_uint filled < 256 /\ to_uint candidate_index < 544)); last first.
- skip => &hr hpre; split; first exact hpre.
  move=> ci cl e f l hncl [#] _ h1 h2 hok hf hn hinv hcl.
  have h0 : csz (bufbits buf) (to_uint ci) = 0 by apply csz_end; smt().
  rewrite (mb_inv_end _ (to_uint ci) l) //.
  have hsplit : sreject (Array272.sub buf 0 272)
    = nsamp buf (to_uint ci)
      ++ map scoeff (filter saccept (drop (to_uint ci) (scands (Array272.sub buf 0 272)))).
  - rewrite -nsamp_full /nsamp -map_cat -filter_cat cat_take_drop take_oversize //.
    by rewrite size_scands size_sub.
  have hfull : filled_ok e (sreject (Array272.sub buf 0 272)) (to_uint f).
  - rewrite hsplit; case: (to_uint f = 256) => hf256; first by apply filled_ok_full.
    have hci : to_uint ci = 544 by move: hok => @/filled_ok [_ hmin]; smt().
    rewrite hci drop_oversize /= ?cats0; first by rewrite size_scands size_sub.
    by move: hok; rewrite hci.
  by move: hfull => @/filled_ok [-> ->].
(* the candidate, its acceptance bit (declassified) and its coefficient *)
seq 17 : (
     randombytes = buf
  /\ 256 <= to_uint candidate_index < 544 /\ to_uint filled < 256
  /\ filled_ok error (nsamp buf (to_uint candidate_index)) (to_uint filled)
  /\ to_uint filled = ccnt (bufbits buf) (to_uint candidate_index)
  /\ !(to_uint candidate_index <= 512 /\ to_uint filled <= 248)
  /\ mb_inv (bufbits buf) (to_uint candidate_index + 1) leak
  /\ to_uint (zeroextu64 accepted)
       = b2i (saccept (nth W8.zero (scands (Array272.sub buf 0 272))
                         (to_uint candidate_index)))
  /\ coefficient
       = - (sred32 (zeroextu32 (nth W8.zero (scands (Array272.sub buf 0 272))
                                  (to_uint candidate_index)))
            - W32.of_int Eta)).
- wp; skip => &hr [#] hb h1 h2 hok hf hn hinv hcl hc.
  have [hf256 hn544] : to_uint filled{hr} < 256 /\ to_uint candidate_index{hr} < 544 by smt().
  have hsh : to_uint (candidate_index{hr} `>>` W8.one) = to_uint candidate_index{hr} %/ 2.
  - by rewrite /(`>>`) /= W64.to_uint_shr.
  rewrite hsh cand_extractE hb /SLH64.protect_32 /=.
  rewrite -(nth_scands buf) 1:#smt:(W64.to_uint_cmp).
  have hacc : to_uint (zeroextu64 ((zeroextu32 (nth W8.zero (scands (Array272.sub buf 0 272))
                                       (to_uint candidate_index{hr}))
                 - W32.of_int rej_bound) `>>` W8.of_int 31))
              = b2i (saccept (nth W8.zero (scands (Array272.sub buf 0 272))
                                (to_uint candidate_index{hr}))).
  - apply accepted_bitE; rewrite nth_scands 1:#smt:(W64.to_uint_cmp) /=.
    by case: (to_uint candidate_index{hr} %% 2 = 0) => _;
         [exact to_uint_lonib_lt16 | exact to_uint_hinib_lt16].
  rewrite hacc /=; do! split => //; 1..2: smt().
  apply (mb_inv_stepE _ (to_uint candidate_index{hr})) => //; rewrite csz_ph4 1..3:/# //.
  by apply chunk1E; move: hacc; rewrite to_uint_zeroextu64 bufbits_nth 1:/#.
(* the store at the first missing position, which advances if the      *)
(* candidate is accepted                                               *)
wp; skip => &hr [#] hb h1 h2 hf256 hok hf hn hinv hacc hco.
pose z := nth W8.zero (scands (Array272.sub buf 0 272)) (to_uint candidate_index{hr}).
have hfD : to_uint (filled{hr} + zeroextu64 accepted{hr})
           = to_uint filled{hr} + b2i (saccept z).
- by rewrite W64.to_uintD_small hacc -/z; smt(W64.to_uint_cmp).
have hnD : to_uint (candidate_index{hr} + W64.one) = to_uint candidate_index{hr} + 1.
- by rewrite W64.to_uintD_small /= /#.
rewrite /= hb WE64.slt0_andw !WE64.slt0_sub //= ?hfD ?hnD; 1,2: smt(W64.to_uint_cmp).
have hbn := bufbits_nth buf (to_uint candidate_index{hr}) _; 1: smt().
split; first by smt().
split.
- rewrite nsampS 1:#smt:(W64.to_uint_cmp) -/z hco -/z.
  case: (saccept z) => hz /=.
  - by rewrite scoeffE //; exact filled_ok_snoc.
  rewrite cats0; move: hok => @/filled_ok [hag hmin]; split => //.
  rewrite /agree => i hi hi2.
  move: hag => @/agree /(_ i hi hi2) <-.
  by rewrite Array256.get_setE 1:/# ifF 1:/#.
rewrite ccntS 1:size_bufbits 1:/# -hf hbn -/z; do! split => //; smt().
qed.

(* -------------------------------------------------------------------- *)
(* rejection_sample_one_block: filled_ok and the trace together         *)
lemma error_4x__rejection_sample_one_blockP (f0 : int) (S : W8.t list) (blk : W8.t Array136.t) :
  hoare [ M.error_4x__rejection_sample_one_block :
       randombytes = blk /\ to_uint filled = f0 /\ f0 < 256
    /\ agree error 0 (sreject S) /\ f0 = min 256 (size (sreject S))
    ==>
       res.`1 = map w32b (pref (256 - f0) (sbits (Array136.to_list blk)))
    /\ agree res.`2 0 (sreject (S ++ Array136.to_list blk))
    /\ to_uint res.`3 = min 256 (size (sreject (S ++ Array136.to_list blk))) ].
proof.
proc => /=.
(* the reductions modulo 5, for Eta = 2, as one assignment *)
proc change ^while.^if.^if : { coefficient <- sred32 coefficient; }.
- by inline *; if{1}; auto => /> &2 *; rewrite /sred32; smt().
proc change ^while.^if{2}.^if.^if : { coefficient <- sred32 coefficient; }.
- by inline *; if{1}; auto => /> &2 *; rewrite /sred32; smt().
seq 5 : (
     randombytes = blk /\ 0 <= f0 < 256
  /\ to_uint xof_offset <= 136
  /\ filled_ok error (sreject (S ++ Array136.sub randombytes 0 (to_uint xof_offset))) (to_uint filled)
  /\ to_uint filled = min 256 (f0 + count idfun (sbits (Array136.sub blk 0 (to_uint xof_offset))))
  /\ leak = map w32b (pref (256 - f0) (sbits (Array136.sub blk 0 (to_uint xof_offset))))
  /\ condition_loop = (stop_sampling <> W64.one)
  /\ stop_sampling = W64.of_int (b2i (!(to_uint xof_offset < 136 /\ to_uint filled < 256)))).
- by auto => &hr |> hf hag hmin; rewrite /sbits /scands /= cats0 /filled_ok; smt(W64.to_uint_cmp).
while (
     randombytes = blk /\ 0 <= f0 < 256
  /\ to_uint xof_offset <= 136
  /\ filled_ok error (sreject (S ++ Array136.sub randombytes 0 (to_uint xof_offset))) (to_uint filled)
  /\ to_uint filled = min 256 (f0 + count idfun (sbits (Array136.sub blk 0 (to_uint xof_offset))))
  /\ leak = map w32b (pref (256 - f0) (sbits (Array136.sub blk 0 (to_uint xof_offset))))
  /\ condition_loop = (stop_sampling <> W64.one)
  /\ stop_sampling = W64.of_int (b2i (!(to_uint xof_offset < 136 /\ to_uint filled < 256)))); last first.
- skip => &hr hpre; split; 1: exact hpre.
  move=> cl e f l st off hncl [#] hb _ _ hoff hok hf hl hcl hst.
  have hb' : !(to_uint off < 136 /\ to_uint f < 256).
  - by apply of_int_b2i_eq1P; move: hncl; rewrite hcl hst /=.
  case: (136 <= to_uint off) => hoff136.
  - have ho : to_uint off = 136 by smt().
    by move: hok hl; rewrite ho hb PA_272_136.sub_full_136 /filled_ok => -[-> ->] ->.
  rewrite (PA_272_136.sub_split_136 blk (to_uint off)) 1:#smt:(W64.to_uint_cmp) sbits_cat.
  rewrite pref_cat_ge 1:/# -hl /=.
  rewrite catA sreject_cat 1:dvd1z.
  move: hok; rewrite hb => hok.
  by apply (filled_ok_full e _ _ (to_uint f) hok); smt().
exlim xof_offset, filled, leak => off0 fl0 l0.
(* the low nibble: its bit, declassified *)
seq 9 : (
     randombytes = blk /\ 0 <= f0 < 256 /\ xof_offset = off0 /\ filled = fl0
  /\ to_uint off0 < 136
  /\ filled_ok error (sreject (S ++ Array136.sub blk 0 (to_uint off0))) (to_uint fl0)
  /\ to_uint fl0 = f0 + count idfun (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ to_uint fl0 < 256
  /\ l0 = map w32b (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ leak = l0 ++ [w32b (saccept (blk.[to_uint off0] `&` W8.of_int 15))]
  /\ coefficient = zeroextu32 (blk.[to_uint off0] `&` W8.of_int 15)
  /\ condition = saccept (blk.[to_uint off0] `&` W8.of_int 15)
  /\ stop_sampling = W64.zero).
- auto => &hr [#] ->> ->> ->> hb hf0 hf256 hoff hok hf hl hcl hst hc.
  have [ho hfl] : to_uint xof_offset{hr} < 136 /\ to_uint filled{hr} < 256
    by smt(of_int_b2i_eq1P).
  rewrite /= /SLH64.protect_32 hb zext_and15E leak_acceptE 1:to_uint_lonib_lt16.
  rewrite accept_neqE 1:to_uint_lonib_lt16 hl pref_all /=; 1: smt(of_int_b2i_eq1P).
  rewrite -hb; smt(of_int_b2i_eq1P).
(* an accepted coefficient is stored *)
seq 1 : (
     randombytes = blk /\ 0 <= f0 < 256 /\ xof_offset = off0
  /\ to_uint off0 < 136
  /\ to_uint fl0 = f0 + count idfun (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ to_uint fl0 < 256
  /\ l0 = map w32b (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ leak = l0 ++ [w32b (saccept (blk.[to_uint off0] `&` W8.of_int 15))]
  /\ to_uint filled = to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15))
  /\ filled_ok error (sreject (S ++ Array136.sub blk 0 (to_uint off0))
                      ++ halfstep (blk.[to_uint off0] `&` W8.of_int 15)) (to_uint filled)
  /\ stop_sampling = W64.zero).
- if; last first.
  + auto => &hr [[#] hb h0 h1 hx -> hoff hok hf hfl hl hlk hco hc hst] hnc.
    have hlo : !saccept (blk.[to_uint off0] `&` W8.of_int 15) by rewrite -hc.
    by rewrite /halfstep (negbTE _ hlo) /b2i /= cats0; smt().
  auto => &hr [[#] hb h0 h1 hx -> hoff hok hf hfl hl hlk hco hc hst] hcc.
  have hlo : saccept (blk.[to_uint off0] `&` W8.of_int 15) by rewrite -hc.
  rewrite /= W64.to_uintD_small /= 1:/# hlo /b2i /= hco scoeffE //.
  have hok' := filled_ok_snoc _ _ _ (scoeff (blk.[to_uint off0] `&` W8.of_int 15)) hok hfl.
  by rewrite hlk hlo /= hok' /=; smt().
(* the high nibble, read if a coefficient is still missing *)
seq 2 : (
     randombytes = blk /\ 0 <= f0 < 256 /\ xof_offset = off0
  /\ to_uint off0 < 136
  /\ to_uint fl0 = f0 + count idfun (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ to_uint fl0 < 256
  /\ l0 = map w32b (sbits (Array136.sub blk 0 (to_uint off0)))
  /\ leak = l0 ++ [w32b (saccept (blk.[to_uint off0] `&` W8.of_int 15))] ++
       (if to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256
        then [w32b (saccept (blk.[to_uint off0] `>>>` 4))] else [])
  /\ to_uint filled = to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15))
       + (if to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256
          then b2i (saccept (blk.[to_uint off0] `>>>` 4)) else 0)
  /\ filled_ok error (sreject (S ++ Array136.sub blk 0 (to_uint off0 + 1))) (to_uint filled)
  /\ stop_sampling = W64.zero).
- sp 1; if; last first.
  + auto => &hr [[#] hcd hb h0 h1 hx hoff hf hfl hl hlk hfi hok hst] hnc.
    have hge : !(to_uint filled{hr} < 256) by move: hnc; rewrite hcd ultE of_uintK.
    have -> /= : (to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256) = false
      by smt().
    have hfo : filled_ok error{hr} (sreject (S ++ Array136.sub blk 0 (to_uint off0 + 1)))
                 (to_uint filled{hr}).
    - rewrite sreject_stepS136 1:#smt:(W64.to_uint_cmp) catA.
      by apply filled_ok_full => //; smt().
    by rewrite cats0 hfo /=; smt().
  seq 9 : (
       randombytes = blk /\ 0 <= f0 < 256 /\ xof_offset = off0
    /\ to_uint off0 < 136
    /\ to_uint fl0 = f0 + count idfun (sbits (Array136.sub blk 0 (to_uint off0)))
    /\ to_uint fl0 < 256
    /\ l0 = map w32b (sbits (Array136.sub blk 0 (to_uint off0)))
    /\ to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256
    /\ leak = l0 ++ [w32b (saccept (blk.[to_uint off0] `&` W8.of_int 15))] ++
         [w32b (saccept (blk.[to_uint off0] `>>>` 4))]
    /\ to_uint filled = to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15))
    /\ filled_ok error (sreject (S ++ Array136.sub blk 0 (to_uint off0))
                        ++ halfstep (blk.[to_uint off0] `&` W8.of_int 15)) (to_uint filled)
    /\ coefficient = zeroextu32 (blk.[to_uint off0] `>>>` 4)
    /\ condition = saccept (blk.[to_uint off0] `>>>` 4)
    /\ stop_sampling = W64.zero).
  + auto => &hr [[#] hcd hb h0 h1 hx hoff hf hfl hl hlk hfi hok hst] hcc.
    have hlt : to_uint filled{hr} < 256 by move: hcc; rewrite hcd ultE of_uintK.
    rewrite /= /SLH64.protect_32 hb hx zext_shr4E leak_acceptE 1:to_uint_hinib_lt16.
    by rewrite accept_neqE 1:to_uint_hinib_lt16 /= hlk; smt().
  if; last first.
  + auto => &hr [[#] hb h0 h1 hx hoff hf hfl hl hlt hlk hfi hok hco hc hst] hnc.
    have hhi : !saccept (blk.[to_uint off0] `>>>` 4) by rewrite -hc.
    have hfo : filled_ok error{hr} (sreject (S ++ Array136.sub blk 0 (to_uint off0 + 1)))
                 (to_uint filled{hr}).
    - by rewrite sreject_stepS136 1:#smt:(W64.to_uint_cmp) catA (negbTE _ hhi) /= cats0.
    by rewrite hlt /= hfo (negbTE _ hhi) /b2i /=; smt().
  auto => &hr [[#] hb h0 h1 hx hoff hf hfl hl hlt hlk hfi hok hco hc hst] hcc.
  have hhi : saccept (blk.[to_uint off0] `>>>` 4) by rewrite -hc.
  have hfo := filled_ok_snoc _ _ _ (scoeff (blk.[to_uint off0] `>>>` 4)) hok _; 1: smt().
  rewrite /= W64.to_uintD_small /= 1:/# hco scoeffE // hlt /= hfi.
  rewrite hfi in hfo.
  rewrite sreject_stepS136 1:#smt:(W64.to_uint_cmp) catA hhi /=.
  by rewrite hfo hlk hhi /=; smt().
(* the next byte; the loop stops at the end of the block or when full   *)
auto => &hr [#] hb h0 h1 -> hoff hf hfl hl hlk hfi hok -> /=.
have ho1 : to_uint (off0 + W64.one) = to_uint off0 + 1 by rewrite W64.to_uintD_small /= /#.
have hsb := sbits_sub136S blk (to_uint off0) _; 1: smt(W64.to_uint_cmp).
have hF : to_uint filled{hr}
          = min 256 (f0 + count idfun (sbits (Array136.sub blk 0 (to_uint off0 + 1)))).
- by rewrite hsb count_cat /= hfi; smt().
have hL : leak{hr} = map w32b (pref (256 - f0) (sbits (Array136.sub blk 0 (to_uint off0 + 1)))).
- rewrite hsb pref_byte 1:/# hlk hl map_cat /=.
  rewrite (_ : (count idfun (sbits (Array136.sub blk 0 (to_uint off0)))
                + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256 - f0)
             = (to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256)) 1:/#.
  by case: (to_uint fl0 + b2i (saccept (blk.[to_uint off0] `&` W8.of_int 15)) < 256) => _ /=;
    rewrite -catA.
rewrite !uleE /= ho1 -hF -hL hb hok /=.
case: (136 <= to_uint off0 + 1) => h136 /=; [| case: (256 <= to_uint filled{hr}) => h256 /=];
  rewrite /b2i /=; smt().
qed.

(* in the vocabulary of the lanes: round k of an incomplete lane        *)
lemma one_block_laneP (nonce : W8.t list) (k : int) (blk : W8.t Array136.t) :
hoare[ M.error_4x__rejection_sample_one_block :
     randombytes = blk
  /\ Array136.to_list blk = shake256_slice nonce (136 * k) 136
  /\ 0 <= k
  /\ to_uint filled < 256
  /\ sreject_ok nonce (136 * k) error (to_uint filled)
  ==>
     res.`1 = lane_round nonce k
  /\ sreject_ok nonce (136 * (k + 1)) res.`2 (to_uint res.`3) ].
proof.
proc*.
ecall (error_4x__rejection_sample_one_blockP (to_uint filled) (shake256_slice nonce 0 (136 * k)) blk).
auto=> &hr |> hblk hk hlt hok.
move: hok => @/sreject_ok /= [hag hf].
do ! split => //.
move=> _ _ r hr1 hr2 hr3.
have hcat := shake256_slice_cat_block nonce k _ hk hblk.
have [h1 _] := lane_round_step nonce k filled{hr} randombytes{hr} hk hf hblk.
have [<- _] := h1 hlt.
by rewrite -hcat hr1 hr2 hr3.
qed.

(* -------------------------------------------------------------------- *)
(* __sample_polynomials: the invariant s_inv of the lanes, with the     *)
(* trace of the rounds (sp_leak); the variant of the loop is the        *)
(* largest consistent round                                             *)
op s_invL (l : int) (nonce : int -> W8.t list) (k : int) (st : sha3x4)
          (ps : wpoly list) (fs : W64.t list) (lk : leakages) =
  s_inv l nonce k st ps fs /\ lk = sp_leak l nonce k.

lemma error_4x____sample_polynomialsP (rho_ : W8.t Array64.t) (ds0 : W16.t) (n : int) :
phoare[ M.error_4x____sample_polynomials :
     rho_prime = rho_ /\ starting_domain_separator = ds0 /\ polynomials = n
  ==>
     res.`1 = lanes_leak (map (fun i => lpat (to_list rho_ ++ W2u8.to_list (ds0 + W16.of_int i)))
                              (iota_ 0 (nlanes n)))
  /\ forall i, 0 <= i < nlanes n =>
       nth witness [res.`2; res.`3; res.`4; res.`5] i
       = Spoly rho_ (ds0 + W16.of_int i) ] = 1%r.
proof.
have hok := stream_ok_all rho_.
hint +listred -delta nth.
proc=> /=.
proc change [^stop_sampling<- .. ^stop_sampling<- & +1] : {
  stop_sampling <- s_stop (take (nlanes polynomials) [filled0; filled1; filled2; filled3]);
}; first by auto=> &1 &2 h; rewrite s_stop_nlanes /#.
pose nonce (i : int) := to_list rho_ ++ W2u8.to_list (ds0 + W16.of_int i).
pose data := Array4.init nonce.
pose L := nlanes n.
have hL : L = 3 \/ L = 4 by apply nlanesE.
have hdata : forall i, 0 <= i < 4 => data.[i] = nonce i by move=> i hi; rewrite /data initiE.
wp; conseq (_ : _ ==> polynomials = n
  /\ leak = lanes_leak (map (fun i => lpat (nonce i)) (iota_ 0 L))
  /\ forall i, 0 <= i < L =>
       nth witness [polynomial0; polynomial1; polynomial2; polynomial3] i
       = Spoly rho_ (ds0 + W16.of_int i)).
- move=> &hr [_ [_ ->]] l p0 p1 p2 p3; case: (n = 3) => [->> | hn3] /=.
  - rewrite /L /nlanes /=.
    by split => -[-> h]; (split; [by rewrite /nonce | move=> i rgi; have := h i rgi; smt()]).
  by rewrite /L.
(* up to the loop: partial correctness, then losslessness              *)
seq ^while : (true) 1%r 1%r 0%r 0%r
  (polynomials = n
   /\ s_invL L nonce 2 xof_state [polynomial0; polynomial1; polynomial2; polynomial3]
                     [filled0; filled1; filled2; filled3] leak
   /\ stop_sampling = s_stop (take L [filled0; filled1; filled2; filled3])).
- sp.
  seq 1 : (polynomials = n /\ leak = []
           /\ xof_state \sha3for Array4.init (mk_absorbed \o nonce)).
  - wp; ecall (shake256_absorb_66_4xP rho_ ds0).
    auto; move=> &hr |> r hst; apply (sha3for_eqR _ _ _ _ hst).
    by apply Array4.ext_eq => i rgi; rewrite mapiE // !initiE.
  seq 1 : (polynomials = n /\ leak = []
    /\ xof_state \sha3for Array4.init (mk_read (136 * 2) \o nonce)
    /\ (forall i, 0 <= i < 4 =>
          Array272.sub (nth witness [buf0; buf1; buf2; buf3] i) 0 272
          = shake256_slice (nonce i) 0 272)).
  - wp; ecall (error_4x____shake256_squeeze_multiple_blocks_4xP data).
    auto => &hr |> hst; split.
    + apply: (sha3for_eqR _ _ _ _ hst); apply: Array4.ext_eq => i rgi.
      by rewrite mapiE // !initiE.
    move=> _ r hr hb; split.
    + apply: (sha3for_eqR _ _ _ _ hr); apply: Array4.ext_eq => i rgi.
      by rewrite mapiE // !initiE.
    by move=> i h0 h4; rewrite -hdata //; apply hb.
  seq 9 : (polynomials = n
    /\ xof_state \sha3for Array4.init (mk_read (136 * 2) \o nonce)
    /\ Array272.sub buf3 0 272 = shake256_slice (nonce 3) 0 272
    /\ leak = flatten (map (fun i => mb_leak (sbits (shake256_slice (nonce i) 0 272))) (iota_ 0 3))
    /\ (forall i, 0 <= i < 3 =>
          sreject_ok (nonce i) 272 (nth witness [polynomial0; polynomial1; polynomial2] i)
            (to_uint (nth witness [filled0; filled1; filled2] i)))).
  - wp; ecall (error_4x__rejection_sample_multiple_blocksP buf2); wp; ecall (error_4x__rejection_sample_multiple_blocksP buf1).
    wp; ecall (error_4x__rejection_sample_multiple_blocksP buf0).
    auto => &hr [#] hn -> hst hb.
    have /= h0 := hb 0 _ => //; have /= h1 := hb 1 _ => //; have /= h2 := hb 2 _ => //.
    have /= h3 := hb 3 _ => //.
    move=> r0 [-> [ha0 hf0]] r1 [-> [ha1 hf1]] r2 [-> [ha2 hf2]]; rewrite hn hst h3 /=.
    rewrite -iotaredE /= /bufbits h0 h1 h2 /=.
    split; 1: by rewrite !catA.
    move=> i hi; have : i = 0 \/ i = 1 \/ i = 2 by smt().
    by case => [->|[->|->]] /=; rewrite /sreject_ok -?h0 -?h1 -?h2.
  case @[ambient] (n = 4) => hn4.
  - rcondt 1; 1: by auto => /#.
    wp; ecall (error_4x__rejection_sample_multiple_blocksP buf3).
    auto => &hr [#] hn hst h3 -> hr r [-> [ha hf]].
    have hL4 : L = 4 by rewrite /L /nlanes hn4.
    rewrite /s_invL /s_inv hst /= sp_leak2 hn hL4 /=.
    split; last by rewrite /nlanes hn4.
    split; last by rewrite (flatten_iotaS _ 3) //= /bufbits h3.
    move=> i hi; rewrite initiE 1:/# /=.
    case: (i = 3) => [->> /= | hi3]; 1: by rewrite /sreject_ok -h3.
    have := hr i _; 1: smt().
    have : i = 0 \/ i = 1 \/ i = 2 by smt().
    by case => [->|[->|->]].
  rcondf 1; 1: by auto => /#.
  auto => &hr [#] hn hst h3 -> hr.
  have hL3 : L = 3 by rewrite /L /nlanes hn4.
  rewrite /s_invL /s_inv hst /= sp_leak2 hn hL3 /=.
  split; last by rewrite /nlanes hn4.
  move=> i hi; rewrite initiE 1:/# /=.
  have := hr i _; 1: smt().
  have : i = 0 \/ i = 1 \/ i = 2 by smt().
  by case => [->|[->|->]].
- seq 26 : true => //.
  - wp; do 3! (call error_4x__rejection_sample_multiple_blocks_ll; wp).
    wp; call error_4x____shake256_squeeze_multiple_blocks_4x_ll.
    by wp; call shake256_absorb_66_4x_ll; auto.
  wp; if => //.
  by wp; call error_4x__rejection_sample_multiple_blocks_ll.
(* the sampling loop                                                    *)
pose K := max 2 (max (max (stream_fuel (nonce 0)) (stream_fuel (nonce 1)))
                     (max (stream_fuel (nonce 2)) (stream_fuel (nonce 3)))).
have hK : forall i, 0 <= i < 4 => stream_fuel (nonce i) <= K.
- move=> i rgi; have hi : i = 0 \/ i = 1 \/ i = 2 \/ i = 3 by smt().
  by rewrite /K; case: hi => [->|[->|[->|->]]]; smt().
have hoks : forall i, 0 <= i < 4 => stream_ok (nonce i) by move=> i _; apply hok.
while (   polynomials = n
       /\ (exists k, 2 <= k <= K /\ s_invL L nonce k xof_state
               [polynomial0; polynomial1; polynomial2; polynomial3]
               [filled0; filled1; filled2; filled3] leak)
       /\ stop_sampling = s_stop (take L [filled0; filled1; filled2; filled3]))
      (K - argmax idfun (fun k => k <= K /\ s_invL L nonce k xof_state
               [polynomial0; polynomial1; polynomial2; polynomial3]
               [filled0; filled1; filled2; filled3] leak)); last first.
- auto=> &hr [hn [hinv hstop]]; split.
  - by do! split => //; exists 2; rewrite hinv /=; smt().
  move=> f0 f1 f2 f3 l p0 p1 p2 p3 st xf; split.
  (* the variant is exhausted: every lane is full *)
  - move=> [_ [[k [rgk hk]] ->]] hv.
    have := argmax_bounded (fun k => s_invL L nonce k xf [p0; p1; p2; p3] [f0; f1; f2; f3] l) K k _ hk; 1: smt().
    move=> /= [rgm [hm _]].
    have hmK : argmax idfun (fun k => k <= K /\ s_invL L nonce k xf [p0; p1; p2; p3] [f0; f1; f2; f3] l) = K by smt().
    move: hm; rewrite hmK => -[hm _].
    by rewrite -(s_inv_full L nonce K xf [p0; p1; p2; p3] f0 f1 f2 f3).
  clear hinv hstop; move=> -> [_ [[k [rgk [[hxf h] hl]]] hstop]].
  (* the stop flag forces every lane counted to 256 coefficients *)
  have {hstop} hfull : forall i, 0 <= i < L => 256 <= to_uint (nth witness [f0; f1; f2; f3] i).
  - by move=> i rgi; apply (s_stop_full L) => //; [smt() | rewrite hstop].
  (* a full lane holds the first 256 accepted candidates: Spoly      *)
  have hbridge : forall (p : wpoly) (f : W64.t) (i : int),
    0 <= i < 4 =>
    agree p 0 (sreject (shake256_slice data.[i] 0 (136 * k))) =>
    to_uint f = min 256 (size (sreject (shake256_slice data.[i] 0 (136 * k)))) =>
    256 <= to_uint f =>
    p = Spoly rho_ (ds0 + W16.of_int i).
  - move=> p f i rgi hag hf hf256.
    have hdata1 : data.[i] = to_list rho_ ++ W2u8.to_list (ds0 + W16.of_int i).
    - by rewrite /data initiE ~-1://= /nonce.
    have hsz : 256 <= size (sreject (shake256_slice data.[i] 0 (136 * k))) by smt().
    apply Array256.ext_eq => j rgj.
    rewrite (SpolyP rho_ (ds0 + W16.of_int i) (136 * k) j) //; 1: smt(); 1: by move: hsz; rewrite hdata1.
    rewrite -hdata1.
    by apply (agree_nth W32.zero _ _ _ hsz hag rgj).
  split => //; split.
  (* the trace: the lanes are complete *)
  - rewrite hl; apply (sp_leak_lanes L nonce k); 1: smt().
    + by move=> i hi; apply hoks; smt().
    move=> i hi; have /= := h i hi; rewrite initiE 1:/# /= /sreject_ok => -[_ hf].
    by have := hfull i hi; smt().
  move=> i rgi.
  have /= := h i rgi.
  rewrite /sreject_ok => -[hag hf].
  by apply (hbridge (nth witness [p0; p1; p2; p3] i)
                    (nth witness [f0; f1; f2; f3] i) i) => //; [smt() | apply hfull].
(* one iteration: fix the largest consistent block count k           *)
move=> z.
exlim (argmax idfun (fun k => k <= K /\ s_invL L nonce k xof_state
          [polynomial0; polynomial1; polynomial2; polynomial3]
          [filled0; filled1; filled2; filled3] leak)) => k.
case @[ambient]: (2 <= k < K /\ z = K - k) => hkz; last first.
- conseq (_ : false ==> _) => // &hr [->> [[[_ [[k0 [rgk0 hk0]] hstop]] hne] hz]].
  apply: hkz; have := argmax_bounded (fun k => s_invL L nonce k xof_state{hr}
     [polynomial0{hr}; polynomial1{hr}; polynomial2{hr}; polynomial3{hr}]
     [filled0{hr}; filled1{hr}; filled2{hr}; filled3{hr}] leak{hr}) K k0 _ hk0; 1: smt().
  move=> /= [rgm [hm hle]]; split; 2: smt().
  split; 1: smt().
  move=> _; rewrite ltz_def; split; 2: smt().
  apply/negP => hmK; apply: hne; rewrite hstop.
  rewrite -(s_inv_full L nonce K xof_state{hr}
    [polynomial0{hr}; polynomial1{hr}; polynomial2{hr}; polynomial3{hr}]
    filled0{hr} filled1{hr} filled2{hr} filled3{hr}) //.
  by move: hm; rewrite -hmK => -[].
(* the two branches squeeze the same block *)
proc change [1 .. 1] : {
  (aux, aux_0, aux_1, aux_2, aux_3) <@ M.shake256_squeezeblock4x(xof_state,
    Array136.init (fun i => buf0.[0 + i]), Array136.init (fun i => buf1.[0 + i]),
    Array136.init (fun i => buf2.[0 + i]), Array136.init (fun i => buf3.[0 + i]));
  xof_state <- aux;
  buf0 <- Array272.init (fun i => if 0 <= i < 0 + 136 then aux_0.[i - 0] else buf0.[i]);
  buf1 <- Array272.init (fun i => if 0 <= i < 0 + 136 then aux_1.[i - 0] else buf1.[i]);
  buf2 <- Array272.init (fun i => if 0 <= i < 0 + 136 then aux_2.[i - 0] else buf2.[i]);
  buf3 <- Array272.init (fun i => if 0 <= i < 0 + 136 then aux_3.[i - 0] else buf3.[i]);
}; first by if{1}; sim.
(* a complete lane leaks nothing in a round *)
have hlrf : forall nc k p f, sreject_ok nc (136 * k) p f => 256 <= f => lane_round nc k = [].
- by move=> nc k0 p f; rewrite /sreject_ok /lane_round => -[_ ->] h; rewrite ifF /#.
seq 13 : (true) 1%r 1%r 0%r 0%r
  (polynomials = n
   /\ s_invL L nonce (k + 1) xof_state
        [polynomial0; polynomial1; polynomial2; polynomial3]
        [filled0; filled1; filled2; filled3] leak
   /\ stop_sampling = s_stop (take L [filled0; filled1; filled2; filled3])).
- conseq (_ : (polynomials = n
      /\ 2 <= k
      /\ xof_state \sha3for Array4.init (mk_read (136 * k) \o nonce)
      /\ (forall i, 0 <= i < L =>
            let p = nth witness [polynomial0; polynomial1; polynomial2; polynomial3] i in
            let f = nth witness [filled0; filled1; filled2; filled3] i in
            sreject_ok data.[i] (136 * k) p (to_uint f))
      /\ leak = sp_leak L nonce k
      /\ stop_sampling = s_stop (take L [filled0; filled1; filled2; filled3]))
      /\ stop_sampling <> W64.one ==> _).
  - move=> &hr [->> [[[hn [[k0 [rgk0 hk0]] hstop]] hne] _]].
    have := argmax_bounded (fun k => s_invL L nonce k xof_state{hr}
       [polynomial0{hr}; polynomial1{hr}; polynomial2{hr}; polynomial3{hr}]
       [filled0{hr}; filled1{hr}; filled2{hr}; filled3{hr}] leak{hr}) K k0 _ hk0; 1: smt().
    by move=> /= [rgm [[[hxf h] hl] _]]; do! split => //; smt().
  clear hok hoks hK hkz.
  proc rewrite 3 PA_272_136.injecta_272E.
  proc rewrite 4 PA_272_136.injecta_272E.
  proc rewrite 5 PA_272_136.injecta_272E.
  proc rewrite 6 PA_272_136.injecta_272E.
  proc change [^stop_sampling<- .. ^stop_sampling<- & +1] : {
    stop_sampling <- s_stop (take (nlanes polynomials) [filled0; filled1; filled2; filled3]);
  }; first by auto=> &1 &2 h; rewrite s_stop_nlanes /#.
  (* squeeze one more 136-byte block into each lane *)
  seq ^xof_state<- : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k
    /\ (forall i, 0 <= i < L =>
          sreject_ok data.[i] (136 * k)
            (nth witness [polynomial0; polynomial1; polynomial2; polynomial3] i)
            (to_uint (nth witness [filled0; filled1; filled2; filled3] i)))
    /\ aux \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ (forall i, 0 <= i < 4 =>
          Array136.to_list (nth witness [aux_0; aux_1; aux_2; aux_3] i)
          = shake256_slice data.[i] (136 * k) 136)
  ).
  - wp; ecall (shake256_squeezeblock4xP data k).
    auto=> &hr |> hk hxf h hne.
    split.
    - split; 1: smt().
      apply (sha3for_eqR xof_state{hr} (Array4.init (mk_read (136 * k) \o nonce))) => //.
      by apply Array4.ext_eq => i rgi; rewrite mapiE // initiE //= /data initiE.
    move=> _ _ result hr1 hr2 /=.
    apply (sha3for_eqR result.`1 (Array4.map (mk_read (136 * (k + 1))) data)) => //.
    by apply Array4.ext_eq => i rgi; rewrite mapiE // initiE //= /data initiE.
  (* install the squeezed blocks *)
  seq > ^buf3<- : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 0))
    /\ slanesL L data k 0 [polynomial0; polynomial1; polynomial2; polynomial3] [filled0; filled1; filled2; filled3]
    /\ xof_state \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ sblocks_ok data k [buf0; buf1; buf2; buf3]
  ).
  - auto=> &hr |> hk h hxf hblk.
    split; 1: by rewrite iota0.
    split; first by smt().
    move: (hblk 0) (hblk 1) (hblk 2) (hblk 3) => /= 4?.
    by with hint +listred (rewrite /sblocks_ok; apply/allP_range => /=; rewrite !trunc_inject).
  sp 1.
  (* lane 0 *)
  exlim buf0 => b0_.
  seq 1 : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 (0 + 1)))
    /\ slanesL L data k (0 + 1) [polynomial0; polynomial1; polynomial2; polynomial3] [filled0; filled1; filled2; filled3]
    /\ xof_state \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ sblocks_ok data k [buf0; buf1; buf2; buf3]
  ).
  - if.
    - sp 1; wp.
      ecall (one_block_laneP data.[0] k (PA_272_136.truncatea_136 b0_)).
      auto=> &hr |> hk2 hln hxf hblk hlt.
      move: hlt; rewrite ultE of_uintK /= => hlt.
      move: (hblk 0 _) (hln 0 _) => //; [smt() | move=> /= hb0 h0].
      move: h0 => @/sreject_ok /= [hag hf].
      do ! split => //; 1: smt().
      move=> _ _ _ _ _ result hres hok.
      split; 1: by rewrite (flatten_iotaS _ 0) // -catA hres hdata.
      apply slanesLP => /=; 1: smt().
      - by move: hok => //#.
      - by move: (hln 1 _) => //#.
      - by move: (hln 2 _) => //#.
      by move=> hL3; move: (hln 3 _) => //#.
    auto=> &hr |> hk2 hln hxf hblk hge.
    move: hge; rewrite ultE of_uintK /= => hge.
    split.
    - have /= h0 := hln 0 _; 1: smt().
      have := hlrf _ _ _ _ h0 _; 1: smt().
      rewrite hdata // => h00.
      by rewrite -iotaredE /= h00.
    apply (slanesL_advance_full L data k 0) => //=; 1..3: smt().
    by move: (hln 0 _) => // @/sreject_ok /=; smt().

  (* lane 1 *)
  exlim buf1 => b1_.
  seq 1 : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 (1 + 1)))
    /\ slanesL L data k (1 + 1) [polynomial0; polynomial1; polynomial2; polynomial3] [filled0; filled1; filled2; filled3]
    /\ xof_state \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ sblocks_ok data k [buf0; buf1; buf2; buf3]
  ).
  - if.
    - sp 1; wp.
      ecall (one_block_laneP data.[1] k (PA_272_136.truncatea_136 b1_)).
      auto=> &hr |> hk2 hln hxf hblk hlt.
      move: hlt; rewrite ultE of_uintK /= => hlt.
      move: (hblk 1 _) (hln 1 _) => //; [smt() | move=> /= hb1 h0].
      move: h0 => @/sreject_ok /= [hag hf].
      do ! split => //; 1: smt().
      move=> _ _ _ _ _ result hres hok.
      split; 1: by rewrite (flatten_iotaS _ 1) // -catA hres hdata.
      apply slanesLP => /=; 1: smt().
      - by move: (hln 0 _) => //#.
      - by move: hok => //#.
      - by move: (hln 2 _) => //#.
      by move=> hL3; move: (hln 3 _) => //#.
    auto=> &hr |> hk2 hln hxf hblk hge.
    move: hge; rewrite ultE of_uintK /= => hge.
    split.
    - have /= h0 := hln 1 _; 1: smt().
      have := hlrf _ _ _ _ h0 _; 1: smt().
      rewrite hdata // => h00.
      by rewrite -iotaredE /= h00.
    apply (slanesL_advance_full L data k 1) => //=; 1..3: smt().
    by move: (hln 1 _) => // @/sreject_ok /=; smt().

  (* lane 2 *)
  exlim buf2 => b2_.
  seq 1 : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 (2 + 1)))
    /\ slanesL L data k (2 + 1) [polynomial0; polynomial1; polynomial2; polynomial3] [filled0; filled1; filled2; filled3]
    /\ xof_state \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ sblocks_ok data k [buf0; buf1; buf2; buf3]
  ).
  - if.
    - sp 1; wp.
      ecall (one_block_laneP data.[2] k (PA_272_136.truncatea_136 b2_)).
      auto=> &hr |> hk2 hln hxf hblk hlt.
      move: hlt; rewrite ultE of_uintK /= => hlt.
      move: (hblk 2 _) (hln 2 _) => //; [smt() | move=> /= hb2 h0].
      move: h0 => @/sreject_ok /= [hag hf].
      do ! split => //; 1: smt().
      move=> _ _ _ _ _ result hres hok.
      split; 1: by rewrite (flatten_iotaS _ 2) // -catA hres hdata.
      apply slanesLP => /=; 1: smt().
      - by move: (hln 0 _) => //#.
      - by move: (hln 1 _) => //#.
      - by move: hok => //#.
      by move=> hL3; move: (hln 3 _) => //#.
    auto=> &hr |> hk2 hln hxf hblk hge.
    move: hge; rewrite ultE of_uintK /= => hge.
    split.
    - have /= h0 := hln 2 _; 1: smt().
      have := hlrf _ _ _ _ h0 _; 1: smt().
      rewrite hdata // => h00.
      by rewrite -iotaredE /= h00.
    apply (slanesL_advance_full L data k 2) => //=; 1..3: smt().
    by move: (hln 2 _) => // @/sreject_ok /=; smt().

  (* lane 3, sampled only if polynomials = 4 *)
  exlim buf3 => b3_.
  seq 1 : (
       polynomials = n
    /\ 2 <= k
    /\ leak = sp_leak L nonce k ++ flatten (map (fun i => lane_round (nonce i) k) (iota_ 0 L))
    /\ slanesL L data k 4 [polynomial0; polynomial1; polynomial2; polynomial3] [filled0; filled1; filled2; filled3]
    /\ xof_state \sha3for Array4.init (mk_read (136 * (k + 1)) \o nonce)
    /\ sblocks_ok data k [buf0; buf1; buf2; buf3]
  ).
  - if; last first.
    - auto=> &hr |> hk2 hln hxf hblk hn4.
      have hL3 : L = 3 by rewrite /L /nlanes hn4.
      by rewrite hL3 /=; apply slanesL_skip; move: hln; rewrite hL3.
    if.
    - sp 1; wp.
      ecall (one_block_laneP data.[3] k (PA_272_136.truncatea_136 b3_)).
      auto=> &hr |> hk2 hln hxf hblk hlt.
      have hL4 : L = 4 by rewrite /L /nlanes.
      move: hlt; rewrite ultE of_uintK /= => hlt.
      move: (hblk 3 _) (hln 3 _) => // /= hb3 h0.
      move: h0 => @/sreject_ok /= [hag hf].
      do ! split => //; 1: smt().
      move=> _ _ _ _ _ result hres hok.
      split; 1: by rewrite hL4 (flatten_iotaS _ 3) // -catA hres hdata.
      apply slanesLP => /=; 1: smt().
      - by move: (hln 0 _) => //#.
      - by move: (hln 1 _) => //#.
      - by move: (hln 2 _) => //#.
      by move=> _; move: hok => //#.
    auto=> &hr |> hk2 hln hxf hblk hge.
    have hL4 : L = 4 by rewrite /L /nlanes.
    move: hge; rewrite ultE of_uintK /= => hge.
    split.
    - have /= h0 := hln 3 _; 1: smt().
      have := hlrf _ _ _ _ h0 _; 1: smt().
      rewrite hdata // => h00.
      by rewrite hL4 -iotaredE /= h00.
    apply (slanesL_advance_full L data k 3) => //=; 1: smt().
    by move: (hln 3 _) => // @/sreject_ok /=; smt().
  (* the flag re-encodes; the invariant advances to k + 1 *)
  auto=> &hr |> hk2 hln hxf hblk.
  rewrite /s_invL /s_inv hxf sp_leakS //=.
  move=> i rgi.
  by move: (slanesL_wrap L data k _ _ _ hln i rgi) => /#.
- seq 7 : true => //.
  + by wp; call shake256_squeezeblock4x_ll; auto.
  seq 1 : true => //; 1: by if => //; wp; call error_4x__rejection_sample_one_block_ll; auto.
  seq 1 : true => //; 1: by if => //; wp; call error_4x__rejection_sample_one_block_ll; auto.
  seq 1 : true => //; 1: by if => //; wp; call error_4x__rejection_sample_one_block_ll; auto.
  seq 1 : true => //; 1: by if => //; if => //; wp; call error_4x__rejection_sample_one_block_ll; auto.
  by islossless.
(* the variant decreases: k + 1 is consistent *)
- skip=> &hr [hn [hinv hstop]]; split; 1: by do! split => //; exists (k + 1); smt().
  have := argmax_bounded (fun k => s_invL L nonce k xof_state{hr}
     [polynomial0{hr}; polynomial1{hr}; polynomial2{hr}; polynomial3{hr}]
     [filled0{hr}; filled1{hr}; filled2{hr}; filled3{hr}] leak{hr}) K (k + 1) _ hinv; 1: smt().
  by move=> /= [_ [_ hle]]; smt().
- by hoare; conseq (: _ ==> true).
- by [].
- by hoare; conseq (: _ ==> true).
by [].
qed.

(* ==================================================================== *)
(* The trace of the specification (ExpandS)                             *)
(* ==================================================================== *)

(* a candidate of the code is accepted iff the spec's CoeffFromHalfByte *)
(* gives a coefficient                                                  *)
lemma saccept_specE (c : W8.t) : to_uint c < 16 =>
  saccept c = (CoeffFromHalfByte (to_uint c) <> None).
proof.
move=> hc; rewrite /saccept rej_boundE /CoeffFromHalfByte.
by have [] -> /= := Eta_cases; smt().
qed.

lemma sbits_byte_specE (z : W8.t) :
  sbits [z] = [CoeffFromHalfByte (to_uint z %% 16) <> None;
               CoeffFromHalfByte (to_uint z %/ 16) <> None].
proof.
have hlo : to_uint (z `&` W8.of_int 15) = to_uint z %% 16 by rewrite (W8.to_uint_and_mod 4).
have hhi : to_uint (z `>>>` 4) = to_uint z %/ 16 by rewrite W8.to_uint_shr.
rewrite sbits_byte !saccept_specE ?hlo ?hhi //; 1: smt(modz_cmp).
by have := W8.to_uint_cmp z; smt().
qed.

(* the bits of the first t bytes of the stream of the spec              *)
lemma sbits_specS (rho : Bytes66.t) (t : int) : 0 <= t =>
  sbits (shake256_slice (Bytes66.to_list rho) 0 (t + 1))
  = sbits (shake256_slice (Bytes66.to_list rho) 0 t)
    ++ [CoeffFromHalfByte (to_uint (nth witness (SHAKE256 (Bytes66.to_list rho) (t + 1)) t) %% 16) <> None;
        CoeffFromHalfByte (to_uint (nth witness (SHAKE256 (Bytes66.to_list rho) (t + 1)) t) %/ 16) <> None].
proof.
move=> ht; rewrite shake256_slice_cat 1,2:// sbits_cat /=.
have -> : shake256_slice (Bytes66.to_list rho) t 1
          = [nth witness (SHAKE256 (Bytes66.to_list rho) (t + 1)) t].
- by rewrite /shake256_slice /Xof.slice mkseq1 /= /shake256_xof.
by rewrite sbits_byte_specE.
qed.

lemma count_sbits_specE (rho : Bytes66.t) (t : int) : 0 <= t =>
  count idfun (sbits (shake256_slice (Bytes66.to_list rho) 0 t)) = size (bounded_accepted rho t).
proof.
by move=> ht; rewrite count_sbits -sreject_specE // size_map.
qed.

(* the leakage of RejBoundedPoly: the pattern of its stream             *)
lemma RejBoundedPolyL_h (_rho : Bytes66.t) :
  hoare [ RejBoundedPolyL(MLDSA_XOFS).sample : rho = _rho ==>
          res.`2 = accept_leak (lpat (Bytes66.to_list _rho)) ].
proof.
proc; inline MLDSA_XOFS.init.
while (XOFS_state.seed = Bytes66.to_list _rho /\ 0 <= XOFS_state.pos
  /\ j = min 256 (size (bounded_accepted _rho XOFS_state.pos))
  /\ bs = pref 256 (sbits (shake256_slice (Bytes66.to_list _rho) 0 XOFS_state.pos))).
- inline MLDSA_XOFS.next; wp; skip => &hr [#] -> ge0p -> -> hlt /=.
  rewrite sbits_specS // bounded_acceptedS // /bounded_cands /=.
  pose x := sbits (shake256_slice (Bytes66.to_list _rho) 0 XOFS_state.pos{hr}).
  have hx := count_sbits_specE _rho XOFS_state.pos{hr} ge0p; rewrite -/x in hx.
  rewrite pref_byte 1:/# pref_all 1:/#.
  move: (CoeffFromHalfByte (to_uint (nth witness<:W8.t> (SHAKE256 (Bytes66.to_list _rho) (XOFS_state.pos{hr} + 1)) XOFS_state.pos{hr}) %% 16))
        (CoeffFromHalfByte (to_uint (nth witness<:W8.t> (SHAKE256 (Bytes66.to_list _rho) (XOFS_state.pos{hr} + 1)) XOFS_state.pos{hr}) %/ 16)) => o0 o1.
  rewrite (_ : min 256 (size (bounded_accepted _rho XOFS_state.pos{hr})) = count idfun x) 1:/#.
  have hc : count idfun x < 256 by smt().
  case: o0 => [|v0].
  - by case: o1 => [|v1]; case: (count idfun x + 1 < 256) => ? /=;
      rewrite ?hc /= ?cats0 ?size_cat -?cats1 -?catA /=; smt().
  by case: o1 => [|v1]; case: (count idfun x + 1 < 256) => ? /=;
    rewrite ?hc /= ?cats0 ?size_cat -?cats1 -?catA /=; smt().
auto => />; split; 1: by rewrite /bounded_accepted iota0 //= /shake256_slice /Xof.slice mkseq0.
move=> pos hge ge0p.
rewrite (lpatE _ pos) // ?stream_ok_spec ?Bytes66.size_to_list //.
by rewrite -count_sbits count_sbits_specE //; smt().
qed.

end ErrorSamplerT.
