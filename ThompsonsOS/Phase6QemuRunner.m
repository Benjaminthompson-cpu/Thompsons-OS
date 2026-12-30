// SPDX-License-Identifier: GPL-2.0-only
// QEMU 9.1.2 shared-library ABI, verified against its matching release source.
#import "Phase6QemuRunner.h"
#import <dlfcn.h>
#import <pthread.h>
#import <stdatomic.h>
#import <stdlib.h>

static atomic_bool used = false;
static pthread_t worker;
static atomic_bool workerStarted = false;
static void (^finishBlock)(NSString *);
static void finish(NSString *message) {
    void (^callback)(NSString *) = finishBlock;
    finishBlock = nil;
    if (callback) dispatch_async(dispatch_get_main_queue(), ^{ callback(message); });
}
static void *run(void *argument) {
    @autoreleasepool {
        NSDictionary *context = (__bridge_transfer NSDictionary *)argument;
        NSString *path = context[@"path"];
        NSArray<NSString *> *arguments = context[@"arguments"];
        worker = pthread_self();
        atomic_store(&workerStarted, true);
        // UTM also uses an exit handler to contain ordinary QEMU exit() paths
        // to its worker thread. Signals/abort/OS memory termination remain fatal.
        if (atexit_b(^{
            if (atomic_load(&workerStarted) && pthread_equal(pthread_self(), worker)) {
                finish(@"QEMU terminated during initialization. Relaunch Thompsons OS before retrying.");
                atomic_store(&workerStarted, false);
                pthread_exit(NULL);
            }
        }) != 0) {
            finish(@"Could not install the emulator exit handler.");
            atomic_store(&workerStarted, false);
            return NULL;
        }
        void *library = dlopen(path.fileSystemRepresentation, RTLD_LOCAL | RTLD_NOW);
        if (!library) {
            const char *error = dlerror();
            finish(error ? [NSString stringWithUTF8String:error] : @"Could not load the emulator.");
            atomic_store(&workerStarted, false);
            return NULL;
        }
        void (*initialize)(int, char **) = dlsym(library, "qemu_init");
        int (*loop)(void) = dlsym(library, "qemu_main_loop");
        void (*cleanup)(int) = dlsym(library, "qemu_cleanup");
        if (!initialize || !loop || !cleanup) {
            finish(@"The bundled QEMU library has incompatible entry points.");
            atomic_store(&workerStarted, false);
            return NULL;
        }
        int argc = (int)arguments.count;
        char **argv = calloc((size_t)argc + 1, sizeof(char *));
        if (!argv) {
            finish(@"Not enough memory for the emulator arguments.");
            atomic_store(&workerStarted, false);
            return NULL;
        }
        for (int i = 0; i < argc; i++) {
            argv[i] = strdup(arguments[i].UTF8String);
            if (!argv[i]) {
                for (int j = 0; j < i; j++) free(argv[j]);
                free(argv);
                finish(@"Not enough memory for the emulator arguments.");
                atomic_store(&workerStarted, false);
                return NULL;
            }
        }
        initialize(argc, argv);
        int status = loop();
        cleanup(status);
        for (int i = 0; i < argc; i++) free(argv[i]);
        free(argv);
        // QEMU has process-global state: retain the library and never reload.
        atomic_store(&workerStarted, false);
        finish([NSString stringWithFormat:@"QEMU stopped (status %d). Relaunch Thompsons OS before starting another VM.", status]);
    }
    return NULL;
}
@implementation P6QemuRunner
+ (void)start:(NSString *)path arguments:(NSArray<NSString *> *)arguments completion:(void (^)(NSString *))completion {
    if (atomic_exchange(&used, true)) {
        completion(@"Relaunch Thompsons OS before starting another VM.");
        return;
    }
    finishBlock = [completion copy];
    NSDictionary *context = @{@"path": path, @"arguments": arguments};
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setstacksize(&attributes, 8 * 1024 * 1024);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    void *retained = (__bridge_retained void *)context;
    pthread_t created;
    int error = pthread_create(&created, &attributes, run, retained);
    pthread_attr_destroy(&attributes);
    if (error) {
        CFBridgingRelease(retained);
        finish(@"Could not create the emulator worker thread.");
    }
}
@end
