// The OPC UA bridge's value encoding and count reader; run it with a sanitizer.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "open62541.h"

static UA_Variant g_answer;
static UA_StatusCode answer(UA_Client*, UA_NodeId, UA_Variant* out) {
  return UA_Variant_copy(&g_answer, out);
}
#define UA_Client_readValueAttribute answer
#include "../opcua/fraktal_opcua_bridge.cpp"
#include "check.h"

#include <limits>

namespace {
template <typename T>
std::string scalar(T value, int type) {
  UA_Variant v;
  UA_Variant_init(&v);
  UA_Variant_setScalar(&v, &value, &UA_TYPES[type]);
  std::ostringstream out;
  return scalarJson(out, v) ? out.str() : "refused";
}
template <typename T>
bool count(T* data, size_t length, int type, size_t& result) {
  UA_Variant_init(&g_answer);
  if (length == size_t(-1)) UA_Variant_setScalar(&g_answer, data, &UA_TYPES[type]);
  else UA_Variant_setArray(&g_answer, data, length, &UA_TYPES[type]);
  return readPublishedCount(nullptr, UA_NODEID_NULL, result);
}
}  // namespace

int main() {
  CHECK(scalar<UA_Double>(std::numeric_limits<double>::quiet_NaN(), UA_TYPES_DOUBLE) == "null");
  CHECK(scalar<UA_Float>(-std::numeric_limits<float>::infinity(), UA_TYPES_FLOAT) == "null");
  CHECK(scalar<UA_Float>(0.1f, UA_TYPES_FLOAT) == "0.1");
  CHECK(scalar<UA_UInt64>(UINT64_MAX, UA_TYPES_UINT64) == "18446744073709551615");
  // Windows-1252 bytes in a String are not UTF-8: replaced, never passed on.
  char latin[] = "caf\xE9\n";
  CHECK(scalar<UA_String>(UA_STRING(latin), UA_TYPES_STRING) == "\"caf\\ufffd\\n\"");
  char cut[] = "\xE2\x82";
  CHECK(scalar<UA_String>(UA_STRING(cut), UA_TYPES_STRING) == "\"\\ufffd\\ufffd\"");

  // An empty array's data pointer is a sentinel (0x1), not storage.
  for (const int type : {UA_TYPES_DOUBLE, UA_TYPES_STRING, UA_TYPES_BOOLEAN}) {
    UA_Variant empty;
    UA_Variant_init(&empty);
    UA_Variant_setArray(&empty, UA_EMPTY_ARRAY_SENTINEL, 0, &UA_TYPES[type]);
    std::ostringstream out;
    CHECK(scalarJson(out, empty) && out.str() == "[]");
  }
  size_t result = 0;
  CHECK(!count<UA_Int32>(static_cast<UA_Int32*>(UA_EMPTY_ARRAY_SENTINEL), 0, UA_TYPES_INT32, result));
  UA_Int32 seven = 7, negative = -1;
  CHECK(count(&seven, size_t(-1), UA_TYPES_INT32, result) && result == 7);
  CHECK(!count(&negative, size_t(-1), UA_TYPES_INT32, result));
  CHECK(!count(&seven, 1, UA_TYPES_INT32, result));
  UA_Double fraction = 1.5;
  CHECK(!count(&fraction, size_t(-1), UA_TYPES_DOUBLE, result));

  // No handle, no session: every export refuses, none throws.
  CHECK(frk_opcua_connect(nullptr, nullptr, nullptr, nullptr, 0) == 0);
  CHECK(frk_opcua_snapshot_json(nullptr) == nullptr);
  CHECK(frk_opcua_write_string(nullptr, nullptr, nullptr) == 0);
  frk_opcua_disconnect(nullptr);
  void* handle = frk_opcua_create();
  CHECK(handle != nullptr);
  CHECK(frk_opcua_connect(handle, "not a url", nullptr, nullptr, 50) == 0);
  CHECK(frk_opcua_snapshot_json(handle) == nullptr);
  CHECK(frk_opcua_read_values_json(handle, nullptr) == nullptr);
  frk_opcua_destroy(handle);
  FINISH();
}
