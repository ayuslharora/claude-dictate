// Makes the Touch Bar show the same thing with fn held as without, through the call System Settings uses.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
int main(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW);
    long (*normal)(void) = h ? dlsym(h, "DFRPresentationModeGetDefault") : NULL;
    void (*setFn)(long, long) = h ? dlsym(h, "DFRPresentationModeSetFNBehavior") : NULL;
    if (!normal || !setFn) { puts("This Mac has no such Touch Bar setting."); return 1; }
    setFn(normal(), normal());
    return 0;
}
