require import AllCore IntDiv List Distr DList PROM FMap Xreal StdBigop StdOrder.
from Jasmin require import JByte_array JWord.
from JazzEC require import Array256.

from Spec require import Parameters GFq Rq.
from Spec require MLDSA_Security.
require DS_ROM.
require import Leakage.

(* The FIPS 204 game with the leakage of key generation given to the
   adversary, together with the public key: the public key type of the
   game is [BytesPK.t * leakage]. The leaky copies of the schemes of hops
   1 to 5.1 (G0 to G4), on the same oracles as the non-leaky ones, and the
   wrapper [WrapF] which simulates the leakage from the public key. *)

abstract theory MLDSA_ROSep_L.

clone include MLDSA_Security.MLDSA_Security.
import Spec.
import PolyLVec PolyKVec PolyMat.
import Round ZModQ Zq MLDSAParams.

clone DS_ROM.DS_ROM_x2 as DS2L with
  type pkey    <- BytesPK.t * leakage,
  type skey    <- BytesSK.t,
  type msg     <- W8.t list,
  type sig     <- BytesSig.t,
  type leakage <- leakage,
  type RO1.in_t  <- W8.t list * int,
  type RO1.out_t <- W8.t list,
  op   RO1.dout  <- fun _ => dblock,
  type RO2.in_t  <- W8.t list * int,
  type RO2.out_t <- W8.t,
  op   RO2.dout  <- fun _ => W8.dword.

(* the games are instantiated with the oracles of DS2 (DS2.RO1.RO,
   DS2.RO2.RO, RoutedH, ...): the oracles of DS2L are not used *)

(* G0: ML-DSA with SHAKE256 and SHAKE128 as random oracles, key generation
   with its leakage *)
module MLDSA_RO_DSL(H : BlockOracle, G : Oracle) = {
  proc keygen() : (BytesPK.t * leakage) * BytesSK.t = {
    var eps, skpk, sk, pk, kl;
    eps <$ dxi;
    (skpk, kl) <@ MLDSA_RO(H, G).keygen_derand_leak(eps);
    (sk, pk) <- skpk;
    return ((pk, kl), sk);
  }

  proc sign = MLDSA_RO_DS(H, G).sign

  proc verify(pk : BytesPK.t * leakage, m : W8.t list, s : BytesSig.t) : bool = {
    var b;
    b <@ MLDSA_RO_DS(H, G).verify(pk.`1, m, s);
    return b;
  }
}.

(* G0': verification rejects c~ = tr (hop 1) *)
module MLDSA_RO_DS1L(H : BlockOracle, G : Oracle) = {
  proc keygen() : (BytesPK.t * leakage) * BytesSK.t = {
    var r;
    r <@ MLDSA_RO_DSL(H, G).keygen();
    MLDSA_RO_DS1.pkv <- r.`1.`1;
    return r;
  }

  proc sign = MLDSA_RO_DS(H, G).sign

  proc verify(pk : BytesPK.t * leakage, m : W8.t list, sigma : BytesSig.t) : bool = {
    var b;
    b <@ MLDSA_RO_DS1(H, G).verify(pk.`1, m, sigma);
    return b;
  }
}.

(* G2: the scheme queries Htr, Hmu, Hct and XC directly (hop 3) *)
module MLDSA_RO_DS2L(H : BlockOracle, G : Oracle) = {
  proc keygen = MLDSA_RO_DSL(H, G).keygen

  proc sign = MLDSA_RO_DS2(H, G).sign

  proc verify(pk : BytesPK.t * leakage, m : W8.t list, sigma : BytesSig.t) : bool = {
    var b;
    b <@ MLDSA_RO_DS2(H, G).verify(pk.`1, m, sigma);
    return b;
  }
}.

(* G3: the hidden inputs leave the routed oracle (hop 4) *)
module MLDSA_RO_DS3L(H : BlockOracle, G : Oracle) = {
  proc keygen() : (BytesPK.t * leakage) * BytesSK.t = {
    var eps,sk,rho,rhop,_K,_A,al,s1,s2,ss,sl,t,t1,t0,pk,tr,epsp,bs,leakage;
    RO_seed.RO.init();
    RO_S.RO.init();
    RO_rhopp.RO.init();
    RO_v.RO.init();
    eps <$ dxi;
    epsp <- Bytes34.of_list (Bytes32.to_list eps ++ [W8.of_int kvec;W8.of_int lvec]);
    bs <@ Squeeze(RO_seed.RO).squeeze(Bytes34.to_list epsp, 128);
    (rho,rhop,_K) <- ( Bytes32.of_list (take 32 bs)
                     , Bytes64.of_list (take 64 (drop 32 bs))
                     , Bytes32.of_list (drop 96 bs) );
    leakage <- rho_leak rho;
    (_A,al) <@ ExpandA(XOFA_O(G)).sample(rho);
    (ss,sl) <@ ExpandSL(XOFS_O(RO_S.RO)).sample(rhop);
    (s1,s2) <- ss;
    leakage <- lcat leakage sl;
    t <- invnttv (ntt_mulmxv _A (nttv s1)) + s2;
    (t1,t0) <- Power2Round t;
    pk <@ PkEncDec.pkEncode(rho,t1);
    bs <@ Squeeze(H).squeeze(BytesPK.to_list pk, 64);
    tr <- Bytes64.of_list bs;
    sk <@ SkEncDec.skEncode(rho,_K,tr,s1,s2,t0);
    return ((pk, leakage),sk);
  }

  proc sign = MLDSA_RO_DS3(H, G).sign

  proc verify(pk : BytesPK.t * leakage, m : W8.t list, sigma : BytesSig.t) : bool = {
    var b;
    b <@ MLDSA_RO_DS3(H, G).verify(pk.`1, m, sigma);
    return b;
  }
}.

(* G4: the seed blocks are sampled directly, ExpandS and K are constants
   (hop 5.1) *)
module MLDSA_RO_DS4L(H : BlockOracle, G : Oracle) = {
  proc keygen() : (BytesPK.t * leakage) * BytesSK.t = {
    var eps,sk,rho,_A,al,s1,s2,ss,sl,t,t1,t0,pk,tr,bs,r0,r1,leakage;
    RO_S.RO.init();
    RO_rhopp.RO.init();
    RO_v.RO.init();
    eps <$ dxi;
    St5.epsp <- Bytes34.of_list (Bytes32.to_list eps ++ [W8.of_int kvec;W8.of_int lvec]);
    r0 <$ dblock;
    r1 <$ dblock;
    St5.r1 <- r1;
    rho <- Bytes32.of_list (take 32 r0);
    leakage <- rho_leak rho;
    (_A,al) <@ ExpandA(XOFA_O(G)).sample(rho);
    (ss,sl) <@ ExpandSL(XOFS_O(RO_S.RO)).sample(cS);
    (s1,s2) <- ss;
    leakage <- lcat leakage sl;
    t <- invnttv (ntt_mulmxv _A (nttv s1)) + s2;
    (t1,t0) <- Power2Round t;
    pk <@ PkEncDec.pkEncode(rho,t1);
    bs <@ Squeeze(H).squeeze(BytesPK.to_list pk, 64);
    tr <- Bytes64.of_list bs;
    sk <@ SkEncDec.skEncode(rho,cK,tr,s1,s2,t0);
    return ((pk, leakage),sk);
  }

  proc sign = MLDSA_RO_DS3(H, G).sign

  proc verify(pk : BytesPK.t * leakage, m : W8.t list, sigma : BytesSig.t) : bool = {
    var b;
    b <@ MLDSA_RO_DS3(H, G).verify(pk.`1, m, sigma);
    return b;
  }
}.

(* query counting of a leaky adversary *)
module CountAL(A : DS2L.Adversary)(H1 : DS2.POracle1, H2 : DS2.POracle2, O : DS2.SOracle) = {
  proc forge(pk : BytesPK.t * leakage) : W8.t list * BytesSig.t = {
    var r;
    CountH.c <- 0;
    CountS.c <- 0;
    r <@ A(CountH(H1), H2, CountS(O)).forge(pk);
    return r;
  }
}.

(* the seed rho of a public key *)
op pk_rho (pk : BytesPK.t) : Bytes32.t = Bytes32.of_list (take 32 (BytesPK.to_list pk)).

(* The leakage of key generation simulated from the public key: the
   acceptance patterns are drawn by the adversary itself (no oracle query) *)
module (WrapF (A : DS2L.Adversary) : DS2.Adversary)
       (H1 : DS2.POracle1, H2 : DS2.POracle2, O : DS2.SOracle) = {
  proc forge(pk : BytesPK.t) : W8.t list * BytesSig.t = {
    var lp, r;
    lp <$ dkpat;
    r <@ A(H1, H2, O).forge((pk, lcat (rho_leak (pk_rho pk)) lp));
    return r;
  }
}.

end MLDSA_ROSep_L.
