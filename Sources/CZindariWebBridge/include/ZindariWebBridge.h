#ifndef ZINDARI_WEB_BRIDGE_H
#define ZINDARI_WEB_BRIDGE_H

#include <stdint.h>

#if defined(__wasm__)

/// Implemented by the JavaScript runtime. Applies one encoded batch; the bytes are only borrowed.
__attribute__((import_module("zindari"), import_name("commit")))
void zindari_host_commit(const uint8_t *_Nonnull bytes, uint32_t count);

/// Implemented by the JavaScript runtime. Receives the message of an error that is about to stop the program.
__attribute__((import_module("zindari"), import_name("report")))
void zindari_host_report(const uint8_t *_Nonnull message, uint32_t count);

#endif
#endif
