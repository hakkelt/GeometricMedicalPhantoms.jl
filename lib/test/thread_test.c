/* Checks that the frames of a torso phantom do not depend on the number of threads, that the number can
 * change between calls, and that rendering works while the garbage collector stops the threads. */

#include "geometric_medical_phantoms.h"
#include <math.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define N 32
#define FRAMES 40
#define VALUES (N * N * N * FRAMES)

#define CHECK(condition) \
    do { \
        if (!(condition)) { \
            fprintf(stderr, "Failed: %s\n", #condition); \
            exit(1); \
        } \
    } while (0)

static double resp[FRAMES];
static float *reference, *frames;

static void render(float *out, int n_frames)
{
    CHECK(gmp_create_torso_phantom_3d(N, N, N, n_frames, resp, NULL, NULL, NULL, NULL, NULL, out) == 0);
}

static void *render_in_thread(void *arg)
{
    /* Often enough for the garbage collector to run while the main thread waits. */
    for (int i = 0; i < 3000; i++)
        render(frames, 4);
    return arg;
}

static void check_other_thread(void)
{
    pthread_t thread;
    CHECK(pthread_create(&thread, NULL, render_in_thread, NULL) == 0);
    CHECK(pthread_join(thread, NULL) == 0);
}

static void on_interrupt(int sig) { (void)sig; }

int main(int argc, char **argv)
{
    int repeats = argc > 1 ? atoi(argv[1]) : 200;
    for (int i = 0; i < FRAMES; i++)
        resp[i] = 2.7 + 0.6 * sin(0.3 * i);
    reference = malloc(VALUES * sizeof(float));
    frames = malloc(VALUES * sizeof(float));

    if (argc > 1 && strcmp(argv[1], "single") == 0) {
        /* Julia starts in this thread, with one Julia thread, and runs in another one. */
        CHECK(gmp_init() == 0);
        check_other_thread();
        CHECK(gmp_get_num_threads() == 1);
        CHECK(gmp_get_max_threads() == 1);
        CHECK(gmp_set_num_threads(2) == -1);
        printf("=== Test with one Julia thread passed ===\n");
        return 0;
    }

    if (argc > 1 && strcmp(argv[1], "auto") == 0) {
        /* The library selects the largest number. The optional argument is the expected one. */
        CHECK(gmp_set_num_threads(2) == 0);
        CHECK(gmp_get_num_threads() == 2);
        int max_threads = gmp_get_max_threads();
        CHECK(max_threads >= 2);
        CHECK(argc < 3 || max_threads == atoi(argv[2]));
        CHECK(gmp_set_num_threads(max_threads + 1) == -1);
        CHECK(gmp_set_num_threads(1) == 0);
        render(reference, FRAMES);
        for (int n = 2; n <= max_threads; n *= 2) {
            CHECK(gmp_set_num_threads(n) == 0);
            memset(frames, 0, VALUES * sizeof(float));
            render(frames, FRAMES);
            CHECK(memcmp(frames, reference, VALUES * sizeof(float)) == 0);
        }
        printf("=== Test with at most %d threads passed ===\n", max_threads);
        return 0;
    }

    signal(SIGINT, on_interrupt);
    CHECK(gmp_get_num_threads() == 1);
    CHECK(gmp_set_num_threads(0) == -1);
    CHECK(gmp_set_max_threads(0) == -1);
    CHECK(gmp_get_max_threads() == 0);
    CHECK(gmp_set_max_threads(4) == 0);
    CHECK(gmp_set_max_threads(5) == -1);
    CHECK(gmp_set_max_threads(4) == 0);
    CHECK(gmp_get_max_threads() == 4);
    CHECK(gmp_get_num_threads() == 1);
    CHECK(gmp_set_num_threads(5) == -1);
    CHECK(gmp_set_num_threads(4) == 0);
    CHECK(gmp_get_num_threads() == 4);
    CHECK(signal(SIGINT, on_interrupt) == on_interrupt);

    CHECK(gmp_set_num_threads(1) == 0);
    render(reference, FRAMES);
    for (int i = 0; i < repeats; i++) {
        CHECK(gmp_set_num_threads(1 + i % 4) == 0);
        memset(frames, 0, VALUES * sizeof(float));
        render(frames, FRAMES);
        CHECK(memcmp(frames, reference, VALUES * sizeof(float)) == 0);
    }

    CHECK(gmp_set_num_threads(4) == 0);
    check_other_thread();
    CHECK(memcmp(frames, reference, N * N * N * 4 * sizeof(float)) == 0);

    printf("=== All thread tests passed ===\n");
    return 0;
}
