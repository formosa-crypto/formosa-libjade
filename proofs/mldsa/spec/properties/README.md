# Security proof of the ML-DSA specification

`mldsa_euf_cma` (MLDSA_ROSep_Hop18.ec) reduces the EUF-CMA security of the
FIPS 204 scheme with hedged signing, SHAKE256 and SHAKE128 modelled as two
random oracles (`MLDSA_RO`, `MLDSA_ROSep`), to the security of the target
specification `MLDSATarget` (`security/`), through eighteen game hops.
`mldsa_secure` (MLDSA_Security.ec) composes it with the security proof of
the target (`security/MLDSAProof.ec`, instantiated on the FIPS 204 ring
and parameters in MLDSATargetFIPS.ec as `MP`, the target being `MP.T`):
the advantage against the specification is bounded by MLWE,
SelfTargetMSIS, the Fiat-Shamir-with-aborts terms and the collision terms
of the hash functions.

The adversary receives the leakage of key generation with the public key
(`keygen_derand_leak`: the bytes of rho and the acceptance pattern of
ExpandS): the game is `DS2L.EUF_CMA`, whose public key type is
`BytesPK.t * leakage` (MLDSA_ROSep.ec). Hops 1 to 5.1 (`hop1`, ..., `hop4`,
`hop5_1`) are played on this game, with the schemes `MLDSA_RO_DS`,
`MLDSA_RO_DS1L`, ..., `MLDSA_RO_DS4L` (key generation with its leakage,
around the signing and verification of `MLDSA_RO_DS1`, ..., `MLDSA_RO_DS4`).
In G4 ExpandS reads a fresh hidden oracle on a constant seed, so the
leakage of key generation is simulated from the public key by the
adversary `WrapF(A)` (`G4L_G4W`, MLDSA_ROSep_Hop18.ec). Hops 5.2 to 17
(`hop5`, ..., `hop11`, `hop17` and the equalities `G11_G12`, ...,
`G15_G16`) are played without that leakage, against `WrapF(A)`, and the
reduction to the target is `B(WrapF(A))`.

The standard game, where the adversary receives the public key alone, is
`DS2.EUF_CMA` with the scheme `MLDSA_RO_STD` (key generation by
`keygen_derand`, MLDSA_Security.ec). It is the game above against the
adversary `DropL(A)`, which ignores the leakage of key generation
(`EUF_CMA_DropL`), so the theorem holds there with the same bound, for
the reduction `B(WrapF(DropL(A)))`: `mldsa_secure_std`, and
`mldsa44_secure_std`, `mldsa65_secure_std`, `mldsa87_secure_std` for the
parameter sets.

The specification and the hops use the flat leakage model of
`security/utils/Leakage.ec`: the trace of a signing is the `lcat` of the
declassified values (once, the bytes of rho (`rho_leak`), the leakage of
ExpandA (for each entry of A, `rej_leak` of all the candidates read by
RejNTTPoly, accepted or rejected) and the NTT representation of t0; then
per iteration the bytes of c~ (`ctilde_leak`), the leakage of SampleInBall
(its 8 sign bytes (`signs_leak`) and the pairs (position, byte) of its
rejection loop), the NTT representation of c, and the index of the first
failing polynomial of each rejection test, see spec/MLDSA.ec). ExpandA
returns its leakage with the matrix, and the signing procedure appends the
three first items explicitly, in every hop; keygen and verify ignore the
leakage of ExpandA. From hop 13 on the items of rho and t0 are the ones of
the target (`MP.T.rho_leak`, `MP.T.t0_leak`; `rho_leakE`, `t0_leak_E`),
and from hop 14 on ExpandA is the one of the target, whose leakage
(`MP.T.cands_leak`) is the same list of integers (`expandA_14`). In the
specification and in every hop, the leakage of c~ is an explicit item of
the signing loop, right after the challenge oracle
(`leakage <- lcat leakage (ctilde_leak ct)`), and the challenge oracle (`SIB_RO`, `SIB_RO_O`, `ctl <- ((ct, c), sl)` in hops 1 to
14) returns the leakage of SampleInBall only; from hop 15 on the item is
`ct_leak ct`, right after the query to Hct, as in the target. The target's
trace is the same (`ct_enc` and `rho_enc` are instantiated by the bytes of
c~ and of rho in MLDSATargetFIPS, `ct_leakE`, `rho_leakE`, `bytes_leakE`),
so hops 15 and 16 are plain
equalities of leakage, up to the associativity of `lcat`.

The proof is generic in the parameter set. Every file is an abstract theory
and the files form a single chain of `clone include`:

    MLDSA_ExpandS -> MLDSATargetFIPS -> MLDSA_RO -> MLDSA_ROSep
                  -> MLDSA_ROSep_Hop1 -> ... -> MLDSA_ROSep_Hop18
                  -> MLDSA_Security

The first link clones the specification as the nested theory `Spec`
(`clone MLDSA.MLDSAT as Spec`): the parameters tau, lambda, gamma1_log,
gamma2_div, kvec, lvec, Eta, w_hint stay abstract, constrained by the axiom
`param_sets` (`Parameters.ec`), and the proofs reason by cases on the three
sets where needed (`gamma1_cases`, `gamma2_cases`, `eta_cases`, ...).

`Security44.ec`, `Security65.ec` and `Security87.ec` instantiate the whole
chain on the specification instances `MLDSA44`, `MLDSA65` and `MLDSA87`
(`Spec44.ec`, ...), the ones the implementation proofs (`x86-64/`) are
stated against:

    clone MLDSA_Security.MLDSA_Security as Sec65 with
      theory Spec <- Spec65.MLDSA65.

Since the chain is one namespace, a name must be defined by one file only;
the few lemmas of `MLDSA_RO` that share a name with lemmas of the
specification carry the suffix `_O` (`SampleInBall_O_ll`, ...).
