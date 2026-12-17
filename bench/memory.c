/* Memory use of one backend: the stack of each operation, and its heap
 * allocations.
 *
 *   ./memory <scheme> <backend.so>
 *
 * dlopen's a single backend's common-ABI .so, as bench.c does, and runs each
 * operation on a thread whose stack is a buffer filled beforehand with a
 * pattern. The stack of the operation is the distance from the stack pointer
 * at the call to the deepest byte of the pattern that the call overwrote:
 * the return address, the backend's adapter and the operation itself. Each
 * operation runs MEMORY_ITERS times (env, default 4) on fresh inputs, as in
 * bench.c, and reports the deepest run: the frames do not depend on the
 * data, but a rejection loop could reach a deeper call.
 *
 * On Linux the driver defines malloc, calloc, realloc, aligned_alloc,
 * posix_memalign and free, which take precedence over the C library's for
 * the whole process (it is linked with -rdynamic), and counts the calls made
 * while an operation runs. Elsewhere the count is not available and reads -1.
 *
 * Output is human-readable by default; set BENCH_FORMAT=csv for one row per
 * operation, "scheme,backend,operation,stack_bytes,heap_allocs", with no
 * header. x86-64 only (the backends are). */

#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

/* ---- scheme table (as bench.c) ---- */
typedef enum { KEM, SIG } kind_t;
typedef struct {
  const char *name;
  kind_t kind;
  /* KEM: pk, sk, ct, ss=32, kp_coins=64, enc_coins=32
   * SIG: vk(pk), sk, sig, seed=32, rnd=32 */
  int a, b, c;
} scheme_t;

static const scheme_t SCHEMES[] = {
    {"ML-KEM-512", KEM, 800, 1632, 768},
    {"ML-KEM-768", KEM, 1184, 2400, 1088},
    {"ML-KEM-1024", KEM, 1568, 3168, 1568},
    {"ML-DSA-44", SIG, 1312, 2560, 2420},
    {"ML-DSA-65", SIG, 1952, 4032, 3309},
    {"ML-DSA-87", SIG, 2592, 4896, 4627},
};

/* ---- common ABI signatures ---- */
typedef int (*kem_keypair_t)(uint8_t *, uint8_t *, const uint8_t *);
typedef int (*kem_enc_t)(uint8_t *, uint8_t *, const uint8_t *,
                         const uint8_t *);
typedef int (*kem_dec_t)(uint8_t *, const uint8_t *, const uint8_t *);
typedef void (*sig_keygen_t)(uint8_t *, uint8_t *, const uint8_t *);
typedef int (*sig_sign_t)(uint8_t *, const uint8_t *, const uint8_t *, size_t,
                          const uint8_t *, size_t, const uint8_t *);
typedef int (*sig_verify_t)(const uint8_t *, const uint8_t *, size_t,
                            const uint8_t *, size_t, const uint8_t *);

/* ---- heap allocations, counted while an operation runs ---- */
static volatile int counting;
static volatile long allocs;

#ifdef __linux__
extern void *__libc_malloc(size_t);
extern void *__libc_calloc(size_t, size_t);
extern void *__libc_realloc(void *, size_t);
extern void *__libc_memalign(size_t, size_t);
extern void __libc_free(void *);

void *malloc(size_t n) {
  if (counting) allocs++;
  return __libc_malloc(n);
}
void *calloc(size_t n, size_t m) {
  if (counting) allocs++;
  return __libc_calloc(n, m);
}
void *realloc(void *p, size_t n) {
  if (counting) allocs++;
  return __libc_realloc(p, n);
}
void *aligned_alloc(size_t a, size_t n) {
  if (counting) allocs++;
  return __libc_memalign(a, n);
}
int posix_memalign(void **p, size_t a, size_t n) {
  if (counting) allocs++;
  void *q = __libc_memalign(a, n);
  if (!q) return ENOMEM;
  *p = q;
  return 0;
}
void free(void *p) { __libc_free(p); }
#define HEAP_COUNTED 1
#else
#define HEAP_COUNTED 0
#endif

/* ---- the painted stack ---- */
#define STACK_SIZE ((size_t)8 << 20)
#define PATTERN 0xA5
static uint8_t *stack_buf;

static void paint(void) { memset(stack_buf, PATTERN, STACK_SIZE); }

/* the lowest address of the buffer that no longer holds the pattern; no call
 * to the C library, whose frames would be below the stack pointer this scan
 * runs with */
static uint8_t *low_water(void) {
  const uint64_t *w = (const uint64_t *)stack_buf;
  size_t n = STACK_SIZE / 8, i = 0;
  while (i < n && w[i] == 0xA5A5A5A5A5A5A5A5ULL) i++;
  uint8_t *p = stack_buf + 8 * i, *end = stack_buf + STACK_SIZE;
  while (p < end && *p == PATTERN) p++;
  return p;
}

/* ---- the operations, run by one wrapper ---- */
typedef enum { KEM_KP, KEM_ENC, KEM_DEC, SIG_KG, SIG_SIGN, SIG_VER } op_t;

typedef struct {
  op_t op;
  kem_keypair_t kp;
  kem_enc_t enc;
  kem_dec_t dec;
  sig_keygen_t kg;
  sig_sign_t sign;
  sig_verify_t ver;
  uint8_t *A, *B, *C, *ss, *coins, *seed, *rnd, *msg;
  size_t msglen;
  int r;
  size_t used; /* the stack of the call, in bytes */
} call_t;

/* The stack pointer is read before the call and the deepest byte written
 * right after it, both in the thread: what runs when the thread exits (its
 * TLS destructors) writes below the wrapper too. The stack pointer of the
 * wrapper does not move between the two, the wrapper has no dynamic
 * allocation. */
static void *run_op(void *arg) {
  call_t *c = arg;
  uintptr_t sp;
  __asm__ volatile("mov %%rsp, %0" : "=r"(sp));
  allocs = 0;
  counting = 1;
  switch (c->op) {
  case KEM_KP: c->r = c->kp(c->A, c->B, c->coins); break;
  case KEM_ENC: c->r = c->enc(c->C, c->ss, c->A, c->coins); break;
  case KEM_DEC: c->r = c->dec(c->ss, c->C, c->B); break;
  case SIG_KG: c->kg(c->A, c->B, c->seed); break;
  case SIG_SIGN:
    c->r = c->sign(c->C, c->B, NULL, 0, c->msg, c->msglen, c->rnd);
    break;
  case SIG_VER:
    c->r = c->ver(c->A, NULL, 0, c->msg, c->msglen, c->C);
    break;
  }
  counting = 0;
  uint8_t *low = low_water();
  c->used = (uint8_t *)sp > low ? (size_t)((uint8_t *)sp - low) : 0;
  return NULL;
}

/* run c->op on the painted stack: the stack of the call, and the heap
 * allocations it made */
static size_t run(call_t *c, long *heap) {
  pthread_attr_t attr;
  pthread_t t;
  paint();
  if (pthread_attr_init(&attr) ||
      pthread_attr_setstack(&attr, stack_buf, STACK_SIZE) ||
      pthread_create(&t, &attr, run_op, c) || pthread_join(t, NULL)) {
    perror("pthread");
    exit(2);
  }
  pthread_attr_destroy(&attr);
  *heap = HEAP_COUNTED ? allocs : -1;
  return c->used;
}

/* ---- inputs (as bench.c) ---- */
static uint64_t prng_state = 0x1234567;
static void fill(uint8_t *p, size_t n) {
  for (size_t i = 0; i < n; i++) {
    prng_state = prng_state * 6364136223846793005ULL + 1442695040888963407ULL;
    p[i] = (uint8_t)(prng_state >> 33);
  }
}

#define RND_SEED 0x9e3779b97f4a7c15ULL
static uint64_t rnd_state;
static void next_rnd(uint8_t *p, size_t n) {
  for (size_t i = 0; i < n; i += 8) {
    rnd_state ^= rnd_state << 13;
    rnd_state ^= rnd_state >> 7;
    rnd_state ^= rnd_state << 17;
    memcpy(p + i, &rnd_state, 8);
  }
}

static void *xalloc32(size_t n) {
  void *p = aligned_alloc(32, (n + 31) & ~(size_t)31);
  if (!p) {
    perror("aligned_alloc");
    exit(2);
  }
  return p;
}

/* "_build/pqcrystals-ref_mlkem768.so" -> "pqcrystals-ref" (as bench.c) */
static void lib_backend(const char *path, char *out, size_t n) {
  const char *base = strrchr(path, '/');
  base = base ? base + 1 : path;
  const char *us = strrchr(base, '_');
  size_t len = us ? (size_t)(us - base) : strlen(base);
  if (len >= n) len = n - 1;
  memcpy(out, base, len);
  out[len] = '\0';
}

static int g_csv;
static size_t g_iters = 4;

typedef struct {
  size_t stack;
  long heap;
} use_t;

/* the deepest of g_iters runs of c->op, each after `setup` */
#define MEASURE(c, out, setup)                                                 \
  do {                                                                         \
    (out).stack = 0;                                                           \
    (out).heap = -1;                                                           \
    rnd_state = RND_SEED;                                                      \
    for (size_t _i = 0; _i < g_iters; _i++) {                                  \
      long _h;                                                                 \
      setup;                                                                   \
      size_t _d = run(&(c), &_h);                                              \
      if (_d > (out).stack) (out).stack = _d;                                  \
      if (_h > (out).heap) (out).heap = _h;                                    \
    }                                                                          \
  } while (0)

static void report(const char *path, const scheme_t *s, use_t u0, use_t u1,
                   use_t u2) {
  const char *o0 = s->kind == KEM ? "keypair" : "keygen";
  const char *o1 = s->kind == KEM ? "encaps" : "sign";
  const char *o2 = s->kind == KEM ? "decaps" : "verify";
  if (g_csv) {
    char bk[64];
    lib_backend(path, bk, sizeof bk);
    printf("%s,%s,%s,%zu,%ld\n", s->name, bk, o0, u0.stack, u0.heap);
    printf("%s,%s,%s,%zu,%ld\n", s->name, bk, o1, u1.stack, u1.heap);
    printf("%s,%s,%s,%zu,%ld\n", s->name, bk, o2, u2.stack, u2.heap);
  } else {
    printf("  %-22s %s=%zu/%ld %s=%zu/%ld %s=%zu/%ld"
           " (stack bytes/heap allocations)\n",
           path, o0, u0.stack, u0.heap, o1, u1.stack, u1.heap, o2, u2.stack,
           u2.heap);
  }
}

static void measure_backend(const char *path, const scheme_t *s) {
  void *h = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!h) {
    fprintf(stderr, "  cannot load %s: %s\n", path, dlerror());
    exit(2);
  }
  _Alignas(32) static uint8_t ss[32], coins[64], seed[32], rnd[32], msg[64];
  call_t c = {.A = xalloc32((size_t)s->a), .B = xalloc32((size_t)s->b),
              .C = xalloc32((size_t)s->c), .ss = ss, .coins = coins,
              .seed = seed, .rnd = rnd, .msg = msg, .msglen = sizeof msg};
  fill(coins, 64); fill(seed, 32); fill(rnd, 32); fill(msg, 64);
  use_t u0, u1, u2;

  if (s->kind == KEM) {
    c.kp = dlsym(h, "kem_keypair_derand");
    c.enc = dlsym(h, "kem_enc_derand");
    c.dec = dlsym(h, "kem_dec");
    c.kp(c.A, c.B, coins);          /* A=pk B=sk */
    c.enc(c.C, ss, c.A, coins);     /* C=ct ss=ss */
    c.op = KEM_KP;
    MEASURE(c, u0, next_rnd(coins, 64));
    c.op = KEM_ENC;
    MEASURE(c, u1, next_rnd(coins, 32));
    c.op = KEM_DEC;
    MEASURE(c, u2, (next_rnd(coins, 32), c.enc(c.C, ss, c.A, coins)));
  } else {
    c.kg = dlsym(h, "sig_keygen");
    c.sign = dlsym(h, "sig_sign");
    c.ver = dlsym(h, "sig_verify");
    c.kg(c.A, c.B, seed);                                 /* A=vk B=sk */
    c.sign(c.C, c.B, NULL, 0, msg, sizeof msg, rnd);      /* C=sig */
    c.op = SIG_KG;
    MEASURE(c, u0, next_rnd(seed, 32));
    c.op = SIG_SIGN;
    MEASURE(c, u1, next_rnd(rnd, 32));
    c.op = SIG_VER;
    MEASURE(c, u2, (next_rnd(rnd, 32),
                    c.sign(c.C, c.B, NULL, 0, msg, sizeof msg, rnd)));
  }
  report(path, s, u0, u1, u2);
  free(c.A); free(c.B); free(c.C);
  dlclose(h);
}

int main(int argc, char **argv) {
  if (argc != 3) {
    fprintf(stderr, "usage: %s <scheme> <backend.so>\n", argv[0]);
    return 2;
  }
  const scheme_t *s = NULL;
  for (size_t i = 0; i < sizeof SCHEMES / sizeof *SCHEMES; i++)
    if (!strcmp(argv[1], SCHEMES[i].name)) s = &SCHEMES[i];
  if (!s) { fprintf(stderr, "unknown scheme %s\n", argv[1]); return 2; }

  const char *e = getenv("MEMORY_ITERS");
  if (e) g_iters = strtoul(e, NULL, 10);
  const char *fmt = getenv("BENCH_FORMAT");
  g_csv = fmt && !strcmp(fmt, "csv");

  stack_buf = mmap(NULL, STACK_SIZE, PROT_READ | PROT_WRITE,
                   MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (stack_buf == MAP_FAILED) { perror("mmap"); return 2; }

  measure_backend(argv[2], s);
  return 0;
}
