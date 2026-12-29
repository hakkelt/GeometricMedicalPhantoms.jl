/* Start of Julia and thread count of the library. This is C code, because calling a Julia function starts
 * Julia, and the number of Julia threads is fixed from then on. */

#include <julia.h>
#include <signal.h>
#include <stdint.h>

#ifdef _WIN32
#define GMP_EXPORT __declspec(dllexport)
#else
#include <pthread.h>
#define GMP_EXPORT __attribute__((visibility("default")))
#endif

/* Defined in GeometricMedicalPhantomsLib.jl */
extern int gmp_julia_set_max_threads(int n);
extern int gmp_julia_get_max_threads(void);
extern int gmp_julia_get_pool_size(void);

/* Starts Julia with the current options. In a library that is built for several CPU targets, Julia 1.12 treats
 * the thread that starts it as running Julia code, also after the return to the host program. The garbage
 * collector would then wait for this thread forever when it runs in another thread, so the thread is marked as
 * safe for garbage collection. Every Julia function of the library changes the mark while it runs.
 *
 * On macOS, Julia receives Ctrl-C in addition to the host program. It must not stop a function of the library,
 * because other threads can still write to the buffer of the caller, so interrupts are deferred. */
static int run_julia(int n)
{
    int status = gmp_julia_set_max_threads(n);
    jl_current_task->ptls->defer_signal++;
    jl_gc_safe_enter(jl_current_task->ptls);
    return status;
}

/* Several threads need Julia's handler for invalid memory accesses, because the garbage collector uses
 * them to stop the threads. Julia installs all of its signal handlers or none. The others would change
 * how the host program reacts to signals, such as Ctrl-C, so they are replaced with those of the host. */

#ifdef _WIN32

static const int host_signals[] = {SIGFPE, SIGILL, SIGINT, SIGTERM, SIGABRT};
#define N_HOST_SIGNALS (sizeof(host_signals) / sizeof(host_signals[0]))

static int start_julia_keep_signals(int n)
{
    void (*handlers[N_HOST_SIGNALS])(int);
    for (size_t i = 0; i < N_HOST_SIGNALS; i++)
        handlers[i] = signal(host_signals[i], SIG_DFL);
    int status = run_julia(n);
    for (size_t i = 0; i < N_HOST_SIGNALS; i++)
        signal(host_signals[i], handlers[i] == SIG_ERR ? SIG_DFL : handlers[i]);
    return status;
}

#else

static int start_julia_keep_signals(int n)
{
    struct sigaction actions[NSIG];
    int saved[NSIG] = {0};
    sigset_t mask;
    pthread_sigmask(SIG_SETMASK, NULL, &mask);
    for (int sig = 1; sig < NSIG; sig++)
        saved[sig] = sig != SIGSEGV && sig != SIGBUS && sig != SIGUSR2 && sigaction(sig, NULL, &actions[sig]) == 0;
    int status = run_julia(n);
    for (int sig = 1; sig < NSIG; sig++)
        if (saved[sig])
            sigaction(sig, &actions[sig], NULL);
    pthread_sigmask(SIG_SETMASK, &mask, NULL);
    return status;
}

#endif

/* Starts Julia with a pool of `pool_size` threads, of which the library uses `n`. */
static int start_julia(int pool_size, int n)
{
    static int16_t threads_per_pool[1];
    if (pool_size == 1)
        return run_julia(1);
    threads_per_pool[0] = (int16_t)pool_size;
    jl_options.nthreadpools = 1;
    jl_options.nthreads = (int16_t)pool_size;
    jl_options.nthreads_per_pool = threads_per_pool;
    /* Only the calling thread collects garbage. By default, Julia adds a helper for each thread of the pool. */
    jl_options.nmarkthreads = 1;
    jl_options.handle_signals = JL_OPTIONS_HANDLE_SIGNALS_ON;
    return start_julia_keep_signals(n);
}

GMP_EXPORT int gmp_set_max_threads(int n)
{
    if (n < 1 || n > INT16_MAX)
        return -1;
    if (jl_is_initialized())
        return gmp_julia_get_pool_size() == n ? 0 : -1;
    return start_julia(n, 1);
}

GMP_EXPORT int gmp_get_max_threads(void)
{
    return jl_is_initialized() ? gmp_julia_get_pool_size() : 0;
}

GMP_EXPORT int gmp_set_num_threads(int n)
{
    if (n < 1 || n > INT16_MAX)
        return -1;
    if (jl_is_initialized())
        return gmp_julia_set_max_threads(n);
    if (n == 1)
        return start_julia(1, 1);
    /* The number of cores that this process may use */
    int cores = jl_effective_threads();
    if (cores > INT16_MAX)
        cores = INT16_MAX;
    return start_julia(n > cores ? n : cores, n);
}

GMP_EXPORT int gmp_get_num_threads(void)
{
    return jl_is_initialized() ? gmp_julia_get_max_threads() : 1;
}

GMP_EXPORT int gmp_init(void)
{
    /* The call of a Julia function registers the calling thread. */
    return jl_is_initialized() ? gmp_julia_get_max_threads() < 1 : start_julia(1, 1);
}
