// The ADS bridge against a small fake PLC. The bridge is included, not linked,
// so its internal functions are reachable; run it with a sanitizer.
#include "../ads/fraktal_ads_bridge.cpp"
#include "check.h"

#include <limits>
#include <set>

namespace {
// What the PLC answers with, and what it saw.
std::set<uint32_t> g_open;           // value handles not released
std::vector<uint32_t> g_groups;      // index groups, in call order
uint32_t g_nextHandle = 1;
unsigned long g_readClaim = 0;       // when set: bytes a reply claims to hold
uint32_t g_handleLength = 4;         // length each name->handle entry claims
bool g_throw = false;

uint32_t at(const void* p, size_t index) {
  uint32_t v;
  std::memcpy(&v, static_cast<const uint8_t*>(p) + index * 4, 4);
  return v;
}
void put(void* p, size_t index, uint32_t v) {
  std::memcpy(static_cast<uint8_t*>(p) + index * 4, &v, 4);
}
Leaf leaf(const char* path, uint32_t type, uint32_t size) {
  Leaf lf{};
  lf.symbol = path;
  lf.path = path;
  lf.adsType = type;
  lf.size = size;
  return lf;
}
template <typename T>
std::string encoded(uint32_t type, T value) {
  uint8_t raw[sizeof(T)];
  std::memcpy(raw, &value, sizeof(T));
  return encodeScalar(type, raw, sizeof(T));
}
std::string text(const std::string& bytes) {
  return encodeScalar(ADST_STRING, reinterpret_cast<const uint8_t*>(bytes.data()),
                      bytes.size());
}
}  // namespace

long AdsPortOpenEx() { return 30000; }
long AdsPortCloseEx(long) { return 0; }
long AdsSyncSetTimeoutEx(long, long) { return 0; }
long AdsSyncReadReqEx2(long, AmsAddr*, uint32_t, uint32_t, uint32_t length,
                       void* data, unsigned long* read) {
  if (g_throw) throw std::bad_alloc();
  std::memset(data, 0, length);
  *read = g_readClaim ? g_readClaim : length;
  return 0;
}
long AdsSyncWriteReqEx(long, AmsAddr*, uint32_t, uint32_t, uint32_t, void*) {
  return 0;
}
long AdsSyncReadWriteReqEx2(long, AmsAddr*, uint32_t group, uint32_t count,
                            uint32_t readLength, void* out, uint32_t writeLength,
                            void* in, unsigned long* read) {
  g_groups.push_back(group);
  if (g_throw) throw std::bad_alloc();
  std::memset(out, 0, readLength);
  if (group == 0xF082) {
    for (uint32_t i = 0; i < count; ++i) {
      put(out, i * 2 + 1, g_handleLength);
      const uint32_t handle = g_nextHandle++;
      if (g_handleLength == 4) {
        put(out, count * 2 + i, handle);
        g_open.insert(handle);
      }
    }
  } else if (group == 0xF081) {
    CHECK(writeLength == count * 16);
    for (uint32_t i = 0; i < count; ++i) {
      CHECK(at(in, i * 3) == 0xF006);
      CHECK(g_open.erase(at(in, count * 3 + i)) == 1);
    }
  }
  *read = g_readClaim ? g_readClaim : readLength;
  return 0;
}

int main() {
  // Every scalar, and every length shorter than its type.
  CHECK(encoded<float>(ADST_REAL32, std::numeric_limits<float>::quiet_NaN()) == "null");
  CHECK(encoded<double>(ADST_REAL64, std::numeric_limits<double>::infinity()) == "null");
  CHECK(encoded<double>(ADST_REAL64, 0.1) == "0.1");
  CHECK(encoded<uint64_t>(ADST_UINT64, UINT64_MAX) == "18446744073709551615");
  CHECK(encoded<int64_t>(ADST_INT64, INT64_MIN) == "-9223372036854775808");
  for (const uint32_t type : {ADST_BIT, ADST_UINT8, ADST_INT8, ADST_INT16,
                              ADST_UINT16, ADST_INT32, ADST_UINT32, ADST_INT64,
                              ADST_UINT64, ADST_REAL32, ADST_REAL64})
    CHECK(encodeScalar(type, nullptr, 0).empty());
  const std::vector<uint8_t> seven(7, 1);
  CHECK(encodeScalar(ADST_REAL64, seven.data(), seven.size()).empty());
  // Windows-1252 in, UTF-8 out; no terminator needed inside the length.
  CHECK(text("\x80 \xE9\x81") == "\"\xE2\x82\xAC \xC3\xA9\xEF\xBF\xBD\"");
  CHECK(text(std::string("a\"\\\x01\0z", 6)) == "\"a\\\"\\\\\\u0001\"");

  // Reconnecting releases every handle, in one request to the right service.
  {
    auto* ctx = static_cast<ClientContext*>(frk_ads_create());
    CHECK(frk_ads_connect(ctx, "127.0.0.1.1.1", 851) == 1);
    for (int i = 0; i < 1201; ++i)
      ctx->leaves.push_back(leaf(("P/" + std::to_string(i)).c_str(), ADST_INT32, 4));
    std::vector<Leaf*> all;
    for (auto& lf : ctx->leaves) all.push_back(&lf);
    batchEnsureHandles(*ctx, all);
    CHECK(g_open.size() == 1201);
    std::ostringstream out;
    bool first = true;
    CHECK(sumRead(*ctx, all, out, first));
    CHECK(out.str().rfind("\"P/0\":0,\"P/1\":0", 0) == 0);
    g_groups.clear();
    CHECK(frk_ads_connect(ctx, "127.0.0.1.1.1", 851) == 1);
    CHECK(g_open.empty());
    CHECK((g_groups == std::vector<uint32_t>{0xF081, 0xF081, 0xF081}));

    // Replies that lie about their length are refused, not read past.
    ctx->leaves = {leaf("A", ADST_INT32, 4), leaf("B", ADST_INT32, 4)};
    all = {&ctx->leaves[0], &ctx->leaves[1]};
    for (const uint32_t length : {0xFFFFFFFFu, 0x80000000u, 5u}) {
      g_handleLength = length;
      batchEnsureHandles(*ctx, all);
      CHECK(!all[0]->handle || length == 5u);
      all[0]->handle = all[1]->handle = 0;
    }
    g_handleLength = 4;
    g_readClaim = 0xFFFFFFFFul;
    batchEnsureHandles(*ctx, all);
    out.str("");
    first = true;
    CHECK(sumRead(*ctx, all, out, first));
    CHECK(readLeaf(*ctx, *all[0], out, first));
    g_readClaim = 3;
    out.str("");
    first = true;
    CHECK(!sumRead(*ctx, all, out, first));
    CHECK(out.str().empty() && first);
    CHECK(readLeaf(*ctx, *all[0], out, first) && out.str().empty());
    g_readClaim = 0;
    all[0]->size = 0xFFFFFFFFu;
    CHECK(!sumRead(*ctx, all, out, first));
    CHECK(readLeaf(*ctx, *all[0], out, first) && out.str().empty());
    all[0]->size = 4;

    // A C++ exception ends at the C boundary as a failed call with a reason.
    ctx->discovered = true;
    g_throw = true;
    CHECK(frk_ads_snapshot_json(ctx) == nullptr);
    CHECK(std::strlen(frk_ads_last_error(ctx)) > 0);
    g_throw = false;
    frk_ads_destroy(ctx);
    CHECK(g_open.empty());
  }

  for (const char* bad : {"", "0.0.0.0.1", "0.0.0.0.0.0.0", "0.0.0.0.1.256",
                          "0.0.0.0.1.1x", "-0.0.0.0.1.1"}) {
    uint8_t net[6];
    CHECK(!parseNetId(bad, net));
  }
  frk_ads_destroy(nullptr);
  CHECK(frk_ads_connect(nullptr, "127.0.0.1.1.1", 851) == 0);
  FINISH();
}
