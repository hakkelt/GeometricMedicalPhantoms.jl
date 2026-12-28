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

static void render(float *out)
{
    CHECK(gmp_create_torso_phantom_3d(N, N, N, FRAMES, resp, NULL, NULL, NULL, NULL, NULL, out) == 0);
}

static void *render_in_thread(void *arg)
{
    /* Long enough for the garbage collector to run while the main thread waits. */
    for (int i = 0; i < 1000; i++)
        render(frames);
    return arg;
}

static void on_interrupt(int sig) { (void)sig; }

int main(int argc, char **argv)
{
    int repeats = argc > 1 ? atoi(argv[1]) : 200;
    for (int i = 0; i < FRAMES; i++)
        resp[i] = 2.7 + 0.6 * sin(0.3 * i);
    reference = malloc(VALUES * sizeof(float));
    frames = malloc(VALUES * sizeof(float));

    signal(SIGINT, on_interrupt);
    CHECK(gmp_get_num_threads() == 1);
    CHECK(gmp_set_num_threads(0) == -1);
    CHECK(gmp_set_num_threads(4) == 0);
    CHECK(gmp_get_num_threads() == 4);
    CHECK(gmp_set_num_threads(5) == -1);
    CHECK(signal(SIGINT, on_interrupt) == on_interrupt);

    CHECK(gmp_set_num_threads(1) == 0);
    render(reference);
    for (int i = 0; i < repeats; i++) {
        CHECK(gmp_set_num_threads(1 + i % 4) == 0);
        memset(frames, 0, VALUES * sizeof(float));
        render(frames);
        CHECK(memcmp(frames, reference, VALUES * sizeof(float)) == 0);
    }

    pthread_t thread;
    CHECK(gmp_set_num_threads(4) == 0);
    CHECK(pthread_create(&thread, NULL, render_in_thread, NULL) == 0);
    CHECK(pthread_join(thread, NULL) == 0);
    CHECK(memcmp(frames, reference, VALUES * sizeof(float)) == 0);

    printf("=== All thread tests passed ===\n");
    return 0;
}
