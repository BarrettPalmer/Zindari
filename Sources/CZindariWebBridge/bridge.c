#include "ZindariWebBridge.h"

#include <stdlib.h>

#if defined(__wasm__)

// Defined in Sources/ZindariWeb/WebApplication.swift.
void zindari_swift_dispatch(uint32_t node, uint8_t event);
void zindari_swift_input(uint32_t node, const uint8_t *bytes, uint32_t count);
uint32_t zindari_swift_navigate(const uint8_t *bytes, uint32_t count);
void zindari_swift_respond(uint32_t request, uint32_t status, const uint8_t *bytes, uint32_t count);

// `export_name` keeps the export in source, so applications need no linker flags for it.
__attribute__((export_name("zindari_dispatch")))
void zindari_dispatch(uint32_t node, uint32_t event) {
    zindari_swift_dispatch(node, (uint8_t)event);
}

// The browser writes text into this memory, then passes it to one of the functions below, which frees it.
__attribute__((export_name("zindari_allocate")))
uint8_t *zindari_allocate(uint32_t count) {
    return malloc(count > 0 ? count : 1);
}

__attribute__((export_name("zindari_input")))
void zindari_input(uint32_t node, uint8_t *bytes, uint32_t count) {
    zindari_swift_input(node, bytes, count);
    free(bytes);
}

__attribute__((export_name("zindari_navigate")))
uint32_t zindari_navigate(uint8_t *bytes, uint32_t count) {
    uint32_t handled = zindari_swift_navigate(bytes, count);
    free(bytes);
    return handled;
}

__attribute__((export_name("zindari_respond")))
void zindari_respond(uint32_t request, uint32_t status, uint8_t *bytes, uint32_t count) {
    zindari_swift_respond(request, status, bytes, count);
    free(bytes);
}

#endif
