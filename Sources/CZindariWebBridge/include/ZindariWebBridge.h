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

/// Implemented by the JavaScript runtime. Sends a request; the response arrives in zindari_respond. `head` is a method and a
/// path. Both texts are only borrowed.
__attribute__((import_module("zindari"), import_name("request")))
void zindari_host_request(
    uint32_t request, const uint8_t *_Nullable head, uint32_t head_count, const uint8_t *_Nullable content,
    uint32_t content_count);

/// Implemented by the JavaScript runtime. No response arrives after this call.
__attribute__((import_module("zindari"), import_name("cancel")))
void zindari_host_cancel(uint32_t request);

/// Implemented by the JavaScript runtime. The size in bytes of the data that the server sent with the page.
__attribute__((import_module("zindari"), import_name("data_size")))
uint32_t zindari_host_data_size(void);

/// Implemented by the JavaScript runtime. Writes that data to `bytes`, which must have room for all of it.
__attribute__((import_module("zindari"), import_name("copy_data")))
void zindari_host_copy_data(uint8_t *_Nonnull bytes);

#endif
#endif
