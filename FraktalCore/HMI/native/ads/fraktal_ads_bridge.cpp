// Direct-ADS transport bridge. Wraps TcAdsDll; emits fraktal.opcua.snapshot.v1.
//
// Discovery: SYM_UPLOADINFO2 (0xF00F) -> sizes; SYM_UPLOAD (0xF00B) -> top-level
// symbols; SYM_DT_UPLOAD (0xF00E) -> datatype table. Each datatype entry carries
// its members as nested sub-entries (recursively), referencing member types by
// name. We build a datatype map, then expand the published top-level symbols'
// types into leaf scalars, accumulating dotted names. Leaves get a value handle
// (SYM_HNDBYNAME 0xF003) and are read (SYM_VALBYHND 0xF005).
//
// Publication scope is the PLC's own TF6100 marking, so ADS and OPC UA discover
// the same tree (Part II §3.10): a top-level symbol is expanded when it carries
// {attribute 'OPC.UA.DA' := '1'}, and a member carrying 'OPC.UA.DA' := '0' is
// pruned with its subtree. An image with no DA=1 symbol at all keeps the
// pre-attribute scope (MAIN.* and *Fieldbus* symbols), still pruned by DA=0.
// A path outside the snapshot is still readable/writable by explicit path,
// resolved on demand, within that same pre-attribute reach plus the published
// roots - engineering injections such as MAIN.SimHoldCylinder are deliberately
// unpublished, and narrowing discovery must not widen or remove that reach.
//
// All ADS index groups are pinned against Beckhoff TcAdsDef.h; the datatype
// upload pair (0xF00F/0xF00E) is verified live against the pinned runtime.

#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "fraktal_ads_bridge.h"
#include "TcAdsAPI.h"
#include "TcAdsDef.h"

#include <algorithm>
#include <charconv>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <sstream>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace {

constexpr uint32_t kSymUploadInfo2 = 0xF00F;  // {nSym,nSymSize,nDt,nDtSize,...}
constexpr uint32_t kSymUpload = 0xF00B;        // top-level symbol entries
constexpr uint32_t kSymDtUpload = 0xF00E;      // datatype entries
constexpr uint32_t kSymHndByName = ADSIGRP_SYM_HNDBYNAME;    // 0xF003
constexpr uint32_t kSymValByHnd = ADSIGRP_SYM_VALBYHND;      // 0xF005
constexpr uint32_t kSymReleaseHnd = ADSIGRP_SYM_RELEASEHND;  // 0xF006
constexpr uint32_t kSymInfoByNameEx = ADSIGRP_SYM_INFOBYNAMEEX;  // 0xF009

// Optional trailer sections of AdsSymbolEntry / AdsDatatypeEntry (TwinCAT 3).
// The TcAdsDef.h shipped with this TcAdsDll predates them, so they are pinned
// here and verified live: the parsed OPC.UA.DA markers must match the ones the
// Beckhoff .NET symbol loader reports for the same image.
constexpr uint32_t kSymFlagTypeGuid = 0x0008;   // ADSSYMBOLFLAG_TYPEGUID
constexpr uint32_t kSymFlagAttributes = 0x1000; // ADSSYMBOLFLAG_ATTRIBUTES
constexpr uint32_t kDtFlagTypeGuid = 0x0080;    // ADSDATATYPEFLAG_TYPEGUID
constexpr uint32_t kDtFlagCopyMask = 0x0200;    // ADSDATATYPEFLAG_COPYMASK
constexpr uint32_t kDtFlagMethodInfos = 0x0800; // ADSDATATYPEFLAG_METHODINFOS
constexpr uint32_t kDtFlagAttributes = 0x1000;  // ADSDATATYPEFLAG_ATTRIBUTES

// The TF6100 publication marker {attribute 'OPC.UA.DA' := '0'|'1'}.
enum : int8_t { kDaUnset = -1, kDaHidden = 0, kDaPublished = 1 };
// ADS sum-command index groups (Beckhoff well-known; pin-verify per runtime):
// read N symbols by handle in ONE round trip. Request is N x {iGroup,iOffs,len};
// reply is N x errorCode (uint32) followed by N data blocks in order.
constexpr uint32_t kSumRead = 0xF080;   // ADSIGRP_SUMUP_READ
constexpr uint32_t kSumHndByName = 0xF082;  // ADSIGRP_SUMUP_READWRITE (name->hnd)
// A sum WRITE is an ADS ReadWrite: the request carries n headers plus the
// data, the reply n error codes. 0xF085 is ADSIGRP_SUMUP_ADDDEVNOTE.
constexpr uint32_t kSumWrite = 0xF081;  // ADSIGRP_SUMUP_WRITE
constexpr uint32_t kSumChunk = 500;     // entries per sum request

// Upper bounds on what a PLC may make this process allocate in one reply.
constexpr uint32_t kMaxUploadBytes = 256u * 1024u * 1024u;  // symbol/datatype
constexpr uint32_t kMaxLeafBytes = 64u * 1024u;             // one scalar value
constexpr long long kMaxFieldbusNodes = 4096;

constexpr size_t kMaxLeaves = 40000;   // guardrail (mirrors the OPC UA cap)
constexpr unsigned kMaxDepth = 24;

// Bound every ADS round trip so an unreachable/unrouted target fails fast with a
// clear error instead of hanging the worker isolate (and the UI) on TcAdsDll's
// long default timeout. 4 s covers a slow-but-live remote runtime; a genuinely
// unreachable AmsNetId (no AMS route) returns promptly.
constexpr uint32_t kAdsTimeoutMs = 4000;

// ADS scalar data types (TcAdsDef.h ADST_*). Enough to decode the Fraktal
// contract's published leaves; structs/arrays are expanded, not decoded here.
enum : uint32_t {
  ADST_VOID = 0,
  ADST_INT8 = 16, ADST_UINT8 = 17, ADST_INT16 = 2, ADST_UINT16 = 18,
  ADST_INT32 = 3, ADST_UINT32 = 19, ADST_INT64 = 20, ADST_UINT64 = 21,
  ADST_REAL32 = 4, ADST_REAL64 = 5, ADST_BIT = 33, ADST_STRING = 30,
  ADST_BIGTYPE = 65,  // struct / array / FB: never a leaf
};

std::string jsonEscape(const std::string& s) {
  std::string out;
  out.reserve(s.size() + 2);
  for (char c : s) {
    switch (c) {
      case '"': out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\n': out += "\\n"; break;
      case '\r': out += "\\r"; break;
      case '\t': out += "\\t"; break;
      default:
        if (static_cast<unsigned char>(c) < 0x20) {
          char buf[8];
          std::snprintf(buf, sizeof(buf), "\\u%04x", c);
          out += buf;
        } else {
          out += c;
        }
    }
  }
  return out;
}

// A discovered leaf: dotted ADS symbol name, its scalar type + byte size.
struct Leaf {
  std::string symbol;   // MAIN.PneumaticPress.Status.State
  std::string path;     // PLC1/MAIN/PneumaticPress/Status/State
  uint32_t adsType;
  uint32_t size;
  uint32_t handle = 0;  // SYM_VALBYHND handle (0 = not yet resolved)
};

// One array dimension of a symbol/member/datatype (AdsDatatypeArrayInfo).
struct ArrayDim {
  int32_t lBound;  // ARRAY[-5..5] has a negative lower bound
  uint32_t elements;
};

// One member of a struct datatype (from a datatype sub-entry).
struct Member {
  std::string name;
  std::string typeName;  // resolves into the datatype map (empty = scalar leaf)
  uint32_t offs;
  uint32_t adsType;
  uint32_t size;
  uint16_t subItems;     // >0 means inline-expanded (rare); usually resolves by typeName
  std::vector<ArrayDim> arrays;  // non-empty: this member is an array of typeName
  int8_t da = kDaUnset;  // OPC.UA.DA on this member; kDaHidden prunes the subtree
};

// A datatype: its scalar type (if terminal) and its members (if a struct), or its
// array dimensions + element type name (if a typedef'd array, e.g.
// "ARRAY [1..n] OF ST_Foo").
struct DataType {
  std::string name;
  std::string elementType;  // the `type` field: array element / alias base type
  uint32_t adsType;
  uint32_t size;
  std::vector<Member> members;
  std::vector<ArrayDim> arrays;
};

struct Reader {
  const uint8_t* p;
  const uint8_t* end;
  bool ok = true;
  uint32_t u32() {
    if (p + 4 > end) { ok = false; return 0; }
    uint32_t v;
    std::memcpy(&v, p, 4);
    p += 4;
    return v;
  }
  uint16_t u16() {
    if (p + 2 > end) { ok = false; return 0; }
    uint16_t v;
    std::memcpy(&v, p, 2);
    p += 2;
    return v;
  }
  uint8_t u8() {
    if (p + 1 > end) { ok = false; return 0; }
    return *p++;
  }
  std::string str(size_t n) {
    if (p + n > end) { ok = false; return {}; }
    std::string s(reinterpret_cast<const char*>(p), n);
    p += n;
    return s;
  }
  // A truncated entry is a malformed reply, not a shorter one.
  void skip(size_t n) {
    if (static_cast<size_t>(end - p) < n) { ok = false; p = end; return; }
    p += n;
  }
  size_t remaining() const { return static_cast<size_t>(end - p); }
};

// An entry's own length must cover its fixed header and stay inside what was
// read; zero would loop on the same bytes forever.
bool entryFits(const Reader& r, uint32_t entryLength, uint32_t header) {
  return entryLength >= header && entryLength <= r.remaining();
}
constexpr uint32_t kDtHeaderBytes = 42;   // AdsDatatypeEntry fixed part
constexpr uint32_t kSymHeaderBytes = 30;  // AdsSymbolEntry fixed part

struct ClientContext {
  long port = 0;
  AmsAddr server{};
  bool connected = false;
  bool discovered = false;
  std::string lastError;

  std::vector<Leaf> leaves;
  std::unordered_map<std::string, size_t> leafByPath;  // path -> index in leaves
  std::unordered_set<std::string> excluded;            // on-demand paths
  // Explicitly named paths outside the snapshot (see the header): resolved once
  // by SYM_INFOBYNAMEEX, then read/written by handle like any leaf.
  std::unordered_map<std::string, Leaf> unpublished;
  std::unordered_set<std::string> unresolved;          // asked for, not a scalar
  std::unordered_set<std::string> publishedRoots;      // DA=1 top-level symbols

  template <typename F>
  void forEachLeaf(F f) {
    for (auto& lf : leaves) f(lf);
    for (auto& kv : unpublished) f(kv.second);
  }

  ~ClientContext() { closePort(); }

  // Explicitly release every held value handle in ONE round trip via the
  // sum-write to SYM_RELEASEHND. Best-effort (errors ignored): the port is about
  // to close regardless. Closing the AMS port reclaims handles on a LOCAL
  // runtime, but a ROUTED/REMOTE target does not always reclaim on port close —
  // so without this explicit release, every reconnect/disconnect leaks the whole
  // handle set on the remote PLC and exhausts its symbol-server pool
  // (CAdsWatchServerR0 "no more handles") within a few sessions.
  void releaseHandles() {
    if (!port) return;
    uint32_t n = 0;
    forEachLeaf([&](Leaf& lf) { if (lf.handle) ++n; });
    if (n == 0) return;
    std::vector<uint32_t> handles;
    handles.reserve(n);
    forEachLeaf([&](Leaf& lf) { if (lf.handle) handles.push_back(lf.handle); });
    // Sum-write request: k x {iGroup=SYM_RELEASEHND, iOffs=0, size=4} headers,
    // then the 4-byte handle values; reply k x error code. Chunked, so one
    // request stays a short native call. Best-effort: the port closes next.
    const uint32_t ig = kSymReleaseHnd, io = 0, sz = 4;
    for (size_t base = 0; base < handles.size(); base += kSumChunk) {
      const uint32_t k = static_cast<uint32_t>(
          std::min<size_t>(kSumChunk, handles.size() - base));
      std::vector<uint8_t> req(static_cast<size_t>(k) * 16);
      for (uint32_t i = 0; i < k; ++i) {
        std::memcpy(&req[i * 12 + 0], &ig, 4);
        std::memcpy(&req[i * 12 + 4], &io, 4);
        std::memcpy(&req[i * 12 + 8], &sz, 4);
        std::memcpy(&req[static_cast<size_t>(k) * 12 + i * 4],
                    &handles[base + i], 4);
      }
      std::vector<uint8_t> codes(static_cast<size_t>(k) * 4);
      unsigned long read = 0;
      const long err = AdsSyncReadWriteReqEx2(
          port, &server, kSumWrite, k, static_cast<uint32_t>(codes.size()),
          codes.data(), static_cast<uint32_t>(req.size()), req.data(), &read);
      // An unreachable PLC times out every chunk; giving up at the first
      // failure keeps the release inside the client's call timeout, so the
      // port still closes (and the PLC reclaims the handles itself).
      if (err != 0) break;
    }
  }

  // Close the AMS port, which releases EVERY value handle opened on it in one
  // operation (TwinCAT reclaims a port's handles on close). This is the bulk
  // release for reconnect/disconnect/destroy — far cheaper than ~2670 synchronous
  // SYM_RELEASEHND round trips (tens of seconds). After close, handle numbers are
  // stale, so forget them.
  void closePort() {
    if (port) {
      releaseHandles();   // explicit batch release (reliable for remote targets)
      AdsPortCloseEx(port);
      port = 0;
    }
    forEachLeaf([](Leaf& lf) { lf.handle = 0; });
  }
};

// Read `arrayDim` AdsDatatypeArrayInfo structs ({lBound, elements}) into `out`.
void readArrays(Reader& r, uint16_t arrayDim, std::vector<ArrayDim>& out) {
  for (uint16_t i = 0; i < arrayDim && r.ok; ++i) {
    ArrayDim a;
    a.lBound = static_cast<int32_t>(r.u32());
    a.elements = r.u32();
    out.push_back(a);
  }
}

// An attribute list: u16 count, then per attribute u8 nameLen, u8 valueLen,
// name\0, value\0. Returns the OPC.UA.DA marker, kDaUnset when absent.
int8_t readDaAttribute(Reader& r) {
  int8_t da = kDaUnset;
  const uint16_t n = r.u16();
  for (uint16_t i = 0; i < n && r.ok; ++i) {
    const uint8_t nameLen = r.u8();
    const uint8_t valueLen = r.u8();
    const std::string name = r.str(nameLen); r.skip(1);
    const std::string value = r.str(valueLen); r.skip(1);
    if (!r.ok) break;
    if (name == "OPC.UA.DA")
      da = value == "0" ? kDaHidden : value == "1" ? kDaPublished : kDaUnset;
  }
  if (!r.ok) da = kDaUnset;  // no conditional: GCC refuses to mix int8_t and enum
  return da;
}

// The OPC.UA.DA marker of a datatype entry, read from the sections that follow
// its array info. `r` must be bounded to this entry, so a layout this parser
// does not know loses the marker (kDaUnset) instead of reading the next entry.
int8_t readEntryDa(Reader r, uint32_t flags, uint32_t size, uint16_t subItems) {
  for (uint16_t s = 0; s < subItems && r.ok; ++s) {  // inline sub-entries
    const uint8_t* sub = r.p;
    const uint32_t len = r.u32();
    r.p = sub;
    if (!r.ok || !entryFits(r, len, kDtHeaderBytes)) return kDaUnset;
    r.p += len;
  }
  if (flags & kDtFlagTypeGuid) r.skip(16);
  if (flags & kDtFlagCopyMask) r.skip(size);
  if (flags & kDtFlagMethodInfos) {
    const uint16_t n = r.u16();
    for (uint16_t i = 0; i < n && r.ok; ++i) {
      const uint8_t* method = r.p;
      const uint32_t len = r.u32();
      r.p = method;
      if (!r.ok || !entryFits(r, len, 4)) return kDaUnset;
      r.p = method + len;
    }
  }
  if (!r.ok || !(flags & kDtFlagAttributes)) return kDaUnset;
  return readDaAttribute(r);
}

// Parse a datatype sub-entry (a Member). Returns the total bytes consumed via
// the entry's own entryLength; fills `m`. Layout mirrors AdsDatatypeEntry.
bool parseMember(Reader& r, Member& m) {
  const uint8_t* start = r.p;
  const uint32_t entryLength = r.u32();
  r.p = start;
  if (!r.ok || !entryFits(r, entryLength, kDtHeaderBytes)) {
    r.ok = false;
    return false;
  }
  // Every field is read inside this entry: a lying length cannot reach the
  // next entry, and the outer reader always resumes at the entry's end.
  const uint8_t* entryEnd = start + entryLength;
  Reader e{start + 4, entryEnd};
  e.u32();  // version
  e.u32();  // hashValue
  e.u32();  // typeHashValue
  const uint32_t size = e.u32();
  const uint32_t offs = e.u32();
  const uint32_t adsType = e.u32();
  const uint32_t flags = e.u32();
  const uint16_t nameLen = e.u16();
  const uint16_t typeLen = e.u16();
  const uint16_t commentLen = e.u16();
  const uint16_t arrayDim = e.u16();
  const uint16_t subItems = e.u16();
  std::string name = e.str(nameLen); e.skip(1);
  std::string typeName = e.str(typeLen); e.skip(1);
  e.skip(static_cast<size_t>(commentLen) + 1);
  readArrays(e, arrayDim, m.arrays);  // array info follows the strings
  r.p = entryEnd;
  if (!e.ok) return false;
  m.name = std::move(name);
  m.typeName = std::move(typeName);
  m.offs = offs;
  m.adsType = adsType;
  m.size = size;
  m.subItems = subItems;
  m.da = readEntryDa(Reader{e.p, entryEnd}, flags, size, subItems);
  return true;
}

// Read the datatype table (0xF00E) into a name->DataType map.
bool uploadDatatypes(ClientContext& ctx, uint32_t nDt, uint32_t nDtSize,
                     std::unordered_map<std::string, DataType>& types) {
  if (nDtSize > kMaxUploadBytes) {
    ctx.lastError = "DT upload too large: " + std::to_string(nDtSize);
    return false;
  }
  std::vector<uint8_t> blob(nDtSize);
  unsigned long read = 0;
  long err = AdsSyncReadReqEx2(ctx.port, &ctx.server, kSymDtUpload, 0, nDtSize,
                               blob.data(), &read);
  if (err) {
    ctx.lastError = "DT upload failed: " + std::to_string(err);
    return false;
  }
  Reader r{blob.data(), blob.data() + std::min<size_t>(read, blob.size())};
  for (uint32_t i = 0; i < nDt && r.ok && r.p < r.end; ++i) {
    const uint8_t* start = r.p;
    const uint32_t entryLength = r.u32();
    r.p = start;
    if (!r.ok || !entryFits(r, entryLength, kDtHeaderBytes)) break;
    const uint8_t* entryEnd = start + entryLength;
    Reader e{start + 4, entryEnd};
    e.u32();  // version
    e.u32();  // hashValue
    e.u32();  // typeHashValue
    const uint32_t size = e.u32();
    e.u32();  // offs (0 at top level)
    const uint32_t adsType = e.u32();
    e.u32();  // flags
    const uint16_t nameLen = e.u16();
    const uint16_t typeLen = e.u16();
    const uint16_t commentLen = e.u16();
    const uint16_t arrayDim = e.u16();
    const uint16_t subItems = e.u16();
    std::string name = e.str(nameLen); e.skip(1);
    std::string typeName = e.str(typeLen); e.skip(1);
    e.skip(static_cast<size_t>(commentLen) + 1);
    r.p = entryEnd;
    if (!e.ok) continue;  // this entry is malformed; the next may not be
    DataType dt;
    dt.name = name;
    dt.elementType = typeName;  // element/base type for array or alias datatypes
    dt.adsType = adsType;
    dt.size = size;
    // Array info precedes the sub-entries (AdsDatatypeEntry layout).
    readArrays(e, arrayDim, dt.arrays);
    // Sub-entries (members) follow inline for struct datatypes.
    for (uint16_t s = 0; s < subItems && e.ok; ++s) {
      Member m;
      if (!parseMember(e, m)) break;
      dt.members.push_back(std::move(m));
    }
    types[name] = std::move(dt);
  }
  return true;
}

// Recursively expand a symbol/member into scalar leaves. `arrays` holds THIS
// node's array dimensions (empty for a scalar or struct).
//
// Array elements use the TF6100 OPC UA browse convention the snapshot mapper
// expects — the array node `Foo` contains children `Foo[i]`, i.e. a DOUBLE path
// segment `Foo/Foo[i]` — while the ADS symbol (used for handle-by-name) takes a
// single `[i]` suffix (`Foo[i]`). Getting these to match is what makes arrays
// (config manifest entries, SupportedModes, fieldbus Nodes/Channels, release
// Reasons) resolve over ADS exactly as they do over OPC UA.
void expand(ClientContext& ctx,
            const std::unordered_map<std::string, DataType>& types,
            const std::string& symbol, const std::string& path,
            const std::string& typeName, uint32_t adsType, uint32_t size,
            const std::vector<ArrayDim>& arrays, unsigned depth) {
  if (ctx.leaves.size() >= kMaxLeaves || depth > kMaxDepth) return;

  // Resolve the effective array dimensions: declared on this node (an array
  // member/symbol), or via a typedef'd array datatype ("ARRAY [..] OF T").
  std::vector<ArrayDim> dims = arrays;
  std::string elemType = typeName;
  uint32_t elemAdsType = adsType;
  if (dims.empty()) {
    auto it = types.find(typeName);
    if (it != types.end() && !it->second.arrays.empty()) {
      dims = it->second.arrays;
      elemType = it->second.elementType;
      elemAdsType = it->second.adsType;
    }
  }

  if (!dims.empty()) {
    const ArrayDim dim = dims.front();
    const std::vector<ArrayDim> rest(dims.begin() + 1, dims.end());
    const uint32_t elemSize = dim.elements ? size / dim.elements : size;
    const std::string seg = path.substr(path.rfind('/') + 1);
    for (uint32_t k = 0; k < dim.elements; ++k) {
      if (ctx.leaves.size() >= kMaxLeaves) return;
      const std::string ix =
          "[" + std::to_string(static_cast<int64_t>(dim.lBound) + k) + "]";
      expand(ctx, types, symbol + ix, path + "/" + seg + ix, elemType,
             elemAdsType, elemSize, rest, depth + 1);
    }
    return;
  }

  auto it = types.find(typeName);
  if (it != types.end() && !it->second.members.empty()) {
    for (const auto& m : it->second.members) {
      if (m.da == kDaHidden) continue;  // unpublished, exactly as over TF6100
      expand(ctx, types, symbol + "." + m.name, path + "/" + m.name,
             m.typeName, m.adsType, m.size, m.arrays, depth + 1);
    }
    return;
  }

  // Terminal: a scalar leaf (or an opaque struct with no decodable members —
  // skip those, they are not part of the browse contract the mapper reads).
  if (adsType == ADST_VOID) return;
  Leaf lf;
  lf.symbol = symbol;
  lf.path = path;
  lf.adsType = adsType;
  lf.size = size;
  ctx.leafByPath[path] = ctx.leaves.size();
  ctx.leaves.push_back(std::move(lf));
}

// The pre-attribute reach, matched on the top-level symbol (MAIN.x or GVL.x).
bool inLegacyScope(const std::string& topSymbol) {
  return topSymbol.rfind("MAIN.", 0) == 0 ||
         topSymbol.find("Fieldbus") != std::string::npos;
}

// Inverse of expand()'s naming: "PLC1/MAIN/Foo/Foo[2]/Bar" -> "MAIN.Foo[2].Bar"
// (an array element repeats its array's segment with the index appended).
std::string symbolForPath(const std::string& path) {
  static const std::string kRoot = "PLC1/";
  if (path.compare(0, kRoot.size(), kRoot) != 0) return {};
  std::string out, prev;
  size_t start = kRoot.size();
  while (true) {
    const size_t slash = path.find('/', start);
    const std::string seg = path.substr(
        start, slash == std::string::npos ? std::string::npos : slash - start);
    if (seg.empty()) return {};
    if (!prev.empty() && seg.size() > prev.size() &&
        seg.compare(0, prev.size(), prev) == 0 && seg[prev.size()] == '[') {
      out.resize(out.size() - prev.size());
    } else if (!out.empty()) {
      out += '.';
    }
    out += seg;
    prev = seg;
    if (slash == std::string::npos) break;
    start = slash + 1;
  }
  return out;
}

// "MAIN.Cell.Pusher" -> "MAIN.Cell"; "GVL_X.Topology.Nodes[1]" -> "GVL_X.Topology".
std::string topSymbol(const std::string& symbol) {
  const size_t dot = symbol.find('.');
  if (dot == std::string::npos) return symbol;
  return symbol.substr(0, symbol.find_first_of(".[", dot + 1));
}

// A leaf by browse path: a discovered one, or an explicitly named path outside
// the snapshot, resolved on demand within the reach described in the header.
// Only scalars resolve, so a struct or array can never be written raw.
Leaf* findLeaf(ClientContext& ctx, const std::string& path) {
  auto it = ctx.leafByPath.find(path);
  if (it != ctx.leafByPath.end()) return &ctx.leaves[it->second];
  auto known = ctx.unpublished.find(path);
  if (known != ctx.unpublished.end()) return &known->second;
  if (ctx.unresolved.count(path)) return nullptr;
  const std::string symbol = symbolForPath(path);
  const std::string top = topSymbol(symbol);
  if (symbol.empty() ||
      (!inLegacyScope(top) && !ctx.publishedRoots.count(top))) {
    ctx.unresolved.insert(path);
    return nullptr;
  }
  std::vector<uint8_t> info(16384);  // AdsSymbolEntry with its strings
  unsigned long read = 0;
  const long err = AdsSyncReadWriteReqEx2(
      ctx.port, &ctx.server, kSymInfoByNameEx, 0,
      static_cast<uint32_t>(info.size()), info.data(),
      static_cast<uint32_t>(symbol.size() + 1), const_cast<char*>(symbol.c_str()),
      &read);
  constexpr long kSymbolNotFound = 0x710;  // ADSERR_DEVICE_SYMBOLNOTFOUND
  if (err && err != kSymbolNotFound) {
    ctx.lastError = "symbol info failed: " + std::to_string(err);
    return nullptr;  // transient: ask again next time
  }
  Reader r{info.data(), info.data() + (err ? 0 : read)};
  r.u32();  // entryLength
  r.u32();  // iGroup
  r.u32();  // iOffs
  const uint32_t size = r.u32();
  const uint32_t adsType = r.u32();
  if (!r.ok || size == 0 || adsType == ADST_VOID || adsType == ADST_BIGTYPE) {
    ctx.unresolved.insert(path);
    return nullptr;
  }
  Leaf lf;
  lf.symbol = symbol;
  lf.path = path;
  lf.adsType = adsType;
  lf.size = size;
  return &ctx.unpublished.emplace(path, std::move(lf)).first->second;
}

// Drop unused fixed-array fieldbus elements once the active counts are known.
void pruneFieldbus(ClientContext& ctx);

// Full discovery: symbol upload + datatype walk -> ctx.leaves.
bool discover(ClientContext& ctx) {
  // Reconnect closes+reopens the AMS port before clearing `discovered`, so the
  // port is fresh here and any prior handles were already released by that close
  // (see frk_ads_connect). Leaves are therefore empty on entry; just reset.
  ctx.leaves.clear();
  ctx.leafByPath.clear();
  ctx.unpublished.clear();
  ctx.unresolved.clear();
  ctx.publishedRoots.clear();

  uint32_t info[6] = {0};
  unsigned long read = 0;
  long err = AdsSyncReadReqEx2(ctx.port, &ctx.server, kSymUploadInfo2, 0,
                               sizeof(info), info, &read);
  if (err || read < 16) {
    ctx.lastError = "SYM_UPLOADINFO2 failed: " + std::to_string(err);
    return false;
  }
  const uint32_t nSym = info[0];
  const uint32_t nSymSize = info[1];
  const uint32_t nDt = info[2];
  const uint32_t nDtSize = info[3];

  std::unordered_map<std::string, DataType> types;
  if (!uploadDatatypes(ctx, nDt, nDtSize, types)) return false;

  if (nSymSize > kMaxUploadBytes) {
    ctx.lastError = "SYM_UPLOAD too large: " + std::to_string(nSymSize);
    return false;
  }
  std::vector<uint8_t> symBlob(nSymSize);
  err = AdsSyncReadReqEx2(ctx.port, &ctx.server, kSymUpload, 0, nSymSize,
                          symBlob.data(), &read);
  if (err) {
    ctx.lastError = "SYM_UPLOAD failed: " + std::to_string(err);
    return false;
  }
  struct TopSymbol {
    std::string name, typeName;
    uint32_t adsType, size;
    int8_t da;
  };
  std::vector<TopSymbol> symbols;
  bool anyPublished = false;
  Reader r{symBlob.data(),
           symBlob.data() + std::min<size_t>(read, symBlob.size())};
  for (uint32_t i = 0; i < nSym && r.ok && r.p < r.end; ++i) {
    const uint8_t* start = r.p;
    const uint32_t entryLength = r.u32();
    r.p = start;
    if (!r.ok || !entryFits(r, entryLength, kSymHeaderBytes)) break;
    const uint8_t* entryEnd = start + entryLength;
    Reader e{start + 4, entryEnd};
    e.u32();  // iGroup
    e.u32();  // iOffs
    const uint32_t size = e.u32();
    const uint32_t adsType = e.u32();
    const uint32_t flagWord = e.u32();  // TC3: u16 flags, u16 arrayDim
    const uint16_t nameLen = e.u16();
    const uint16_t typeLen = e.u16();
    const uint16_t commentLen = e.u16();
    std::string name = e.str(nameLen); e.skip(1);
    std::string typeName = e.str(typeLen); e.skip(1);
    e.skip(static_cast<size_t>(commentLen) + 1);
    r.p = entryEnd;
    if (!e.ok) continue;
    int8_t da = kDaUnset;
    {
      Reader tr{e.p, entryEnd};
      const uint16_t flags = static_cast<uint16_t>(flagWord & 0xFFFF);
      std::vector<ArrayDim> ignored;
      readArrays(tr, static_cast<uint16_t>(flagWord >> 16), ignored);
      if (flags & kSymFlagTypeGuid) tr.skip(16);
      if (tr.ok && (flags & kSymFlagAttributes)) da = readDaAttribute(tr);
    }
    anyPublished = anyPublished || da == kDaPublished;
    symbols.push_back({std::move(name), std::move(typeName), adsType, size, da});
  }
  // Discover what the PLC publishes (DA=1 roots, as TF6100 does). An image that
  // marks nothing keeps the pre-attribute MAIN.* / *Fieldbus* scope.
  for (const auto& s : symbols) {
    const bool selected =
        anyPublished ? s.da == kDaPublished : inLegacyScope(s.name);
    if (!selected) continue;
    if (s.da == kDaPublished) ctx.publishedRoots.insert(s.name);
    std::string path = "PLC1/" + s.name;
    for (auto& c : path) if (c == '.') c = '/';
    expand(ctx, types, s.name, path, s.typeName, s.adsType, s.size, {}, 0);
  }
  pruneFieldbus(ctx);  // shrink fixed-size bus arrays to the active nodes/channels
  ctx.discovered = true;
  return true;
}

// Ensure a leaf has a value handle (SYM_HNDBYNAME).
bool ensureHandle(ClientContext& ctx, Leaf& lf) {
  if (lf.handle) return true;
  unsigned long read = 0;
  uint32_t handle = 0;
  long err = AdsSyncReadWriteReqEx2(
      ctx.port, &ctx.server, kSymHndByName, 0, sizeof(handle), &handle,
      static_cast<uint32_t>(lf.symbol.size()),
      const_cast<char*>(lf.symbol.c_str()), &read);
  if (err || read < sizeof(handle)) return false;
  lf.handle = handle;
  return true;
}

// Read a small integer leaf value now (used at discovery time); -1 on failure
// or on a value that is not a non-negative count.
long long readIntLeaf(ClientContext& ctx, Leaf& lf) {
  if (!ensureHandle(ctx, lf)) return -1;
  uint8_t buf[8] = {0};
  unsigned long read = 0;
  uint32_t sz = lf.size ? lf.size : 4;
  if (sz > 8) return -1;
  if (AdsSyncReadReqEx2(ctx.port, &ctx.server, kSymValByHnd, lf.handle, sz, buf,
                        &read))
    return -1;
  if (read < sz) return -1;
  long long v = -1;
  switch (lf.adsType) {
    case ADST_INT8: v = static_cast<int8_t>(buf[0]); break;
    case ADST_UINT8: v = buf[0]; break;
    case ADST_INT16: { int16_t x; std::memcpy(&x, buf, 2); v = x; break; }
    case ADST_UINT16: { uint16_t x; std::memcpy(&x, buf, 2); v = x; break; }
    case ADST_INT32: { int32_t x; std::memcpy(&x, buf, 4); v = x; break; }
    case ADST_UINT32: { uint32_t x; std::memcpy(&x, buf, 4); v = x; break; }
    case ADST_INT64: { int64_t x; std::memcpy(&x, buf, 8); v = x; break; }
    case ADST_UINT64: {
      uint64_t x; std::memcpy(&x, buf, 8);
      v = x > static_cast<uint64_t>(INT64_MAX) ? -1 : static_cast<long long>(x);
      break;
    }
    default: return -1;
  }
  return v < 0 ? -1 : v;
}

// The integer inside the first "[...]" following `marker` in `path`; -1 if none.
int indexAfter(const std::string& path, const std::string& marker) {
  size_t m = path.find(marker);
  if (m == std::string::npos) return -1;
  size_t lb = path.find('[', m);
  if (lb == std::string::npos || lb + 1 >= path.size()) return -1;
  int v = 0;
  size_t i = lb + 1;
  if (path[i] < '0' || path[i] > '9') return -1;
  for (; i < path.size() && path[i] >= '0' && path[i] <= '9'; ++i)
    v = v * 10 + (path[i] - '0');
  return v;
}

// The Fraktal fieldbus GVL sizes Nodes[]/Channels[] to a fixed MAX but only the
// first NodeCount / per-node ChannelCount are wired. TF6100 only browses the
// active ones; ADS SYM_UPLOAD exposes the whole array, so without this the
// on-demand fieldbus read would touch ~thousands of dead slots every refresh and
// stall the worker. Read the counts once and drop the inactive array elements.
// Unreadable counts -> keep everything (correct, just not pruned).
void pruneFieldbus(ClientContext& ctx) {
  std::string topo;  // e.g. "PLC1/GVL_PressFieldbus/Topology"
  for (auto& lf : ctx.leaves) {
    size_t p = lf.path.find("/Topology/");
    if (p != std::string::npos) { topo = lf.path.substr(0, p + 9); break; }
  }
  if (topo.empty()) return;
  const std::string nodesPrefix = topo + "/Nodes/Nodes[";
  const std::string chPrefix = "/Channels/Channels[";
  // The counts are read by path: ChannelCount is OPC.UA.DA=0 (manifest-served),
  // so it is not a discovered leaf.
  Leaf* nc = findLeaf(ctx, topo + "/NodeCount");
  if (!nc) return;
  const long long nodeCount = readIntLeaf(ctx, *nc);
  // A count outside the published array's possible range is not trusted:
  // keep everything rather than loop on it.
  if (nodeCount < 0 || nodeCount > kMaxFieldbusNodes) return;
  std::unordered_map<int, long long> chan;  // active node index -> channel count
  for (int i = 1; i <= static_cast<int>(nodeCount); ++i) {
    Leaf* cc = findLeaf(ctx, nodesPrefix + std::to_string(i) + "]/ChannelCount");
    if (cc) chan[i] = readIntLeaf(ctx, *cc);
  }
  std::vector<Leaf> kept;
  kept.reserve(ctx.leaves.size());
  for (auto& lf : ctx.leaves) {
    if (lf.path.find(nodesPrefix) != std::string::npos) {
      const int ni = indexAfter(lf.path, "/Nodes/Nodes[");
      bool drop = ni > nodeCount;
      if (!drop) {
        const int cj = indexAfter(lf.path, chPrefix);
        auto ci = chan.find(ni);
        const long long cc = ci != chan.end() ? ci->second : -1;
        if (cj >= 0 && cc >= 0 && cj > cc) drop = true;
      }
      if (drop) {
        // Release the server handle before discarding the leaf, or the pruned
        // fieldbus slots leak on the PLC symbol server.
        if (lf.handle) {
          long h = lf.handle;
          AdsSyncWriteReqEx(ctx.port, &ctx.server, kSymReleaseHnd, 0, sizeof(h), &h);
          lf.handle = 0;
        }
        continue;
      }
    }
    kept.push_back(std::move(lf));
  }
  ctx.leaves.swap(kept);
  ctx.leafByPath.clear();
  for (size_t i = 0; i < ctx.leaves.size(); ++i)
    ctx.leafByPath[ctx.leaves[i].path] = i;
}

// TwinCAT STRING is Windows-1252. Code points 0x80..0x9F of that page.
constexpr uint16_t kCp1252High[32] = {
    0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD,
    0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178};

// Windows-1252 bytes as UTF-8, so one PLC string can never make the whole
// snapshot undecodable.
std::string cp1252ToUtf8(const uint8_t* d, size_t n) {
  std::string out;
  out.reserve(n);
  for (size_t i = 0; i < n; ++i) {
    const uint8_t b = d[i];
    const uint32_t cp = b < 0x80 ? b : b < 0xA0 ? kCp1252High[b - 0x80] : b;
    if (cp < 0x80) {
      out += static_cast<char>(cp);
    } else if (cp < 0x800) {
      out += static_cast<char>(0xC0 | (cp >> 6));
      out += static_cast<char>(0x80 | (cp & 0x3F));
    } else {
      out += static_cast<char>(0xE0 | (cp >> 12));
      out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
      out += static_cast<char>(0x80 | (cp & 0x3F));
    }
  }
  return out;
}

// A finite number in shortest round-trip form; JSON has no NaN or Infinity.
// std::to_chars ignores the C locale, so a comma-decimal locale on the panel
// cannot turn it into invalid JSON the way "%g" would.
template <typename F>
std::string jsonNumber(F v) {
  if (!std::isfinite(v)) return "null";
  char buf[64];
  const std::to_chars_result r = std::to_chars(buf, buf + sizeof(buf), v);
  if (r.ec != std::errc()) return "null";
  return std::string(buf, r.ptr);
}

template <typename T>
bool load(const uint8_t* d, size_t len, T& out) {
  if (len < sizeof(T)) return false;
  std::memcpy(&out, d, sizeof(T));
  return true;
}

// Encode one leaf's raw bytes into JSON per its ADS scalar type; "" if
// undecodable or shorter than the type. Shared by the per-symbol (readLeaf)
// and sum-read paths.
std::string encodeScalar(uint32_t adsType, const uint8_t* d, size_t len) {
  switch (adsType) {
    case ADST_BIT: { uint8_t v; return load(d, len, v) ? (v ? "true" : "false") : ""; }
    case ADST_UINT8: { uint8_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_INT8: { int8_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_INT16: { int16_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_UINT16: { uint16_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_INT32: { int32_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_UINT32: { uint32_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_INT64: { int64_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_UINT64: { uint64_t v; return load(d, len, v) ? std::to_string(v) : ""; }
    case ADST_REAL32: { float f; return load(d, len, f) ? jsonNumber(f) : ""; }
    case ADST_REAL64: { double f; return load(d, len, f) ? jsonNumber(f) : ""; }
    case ADST_STRING: {
      size_t n = 0; while (n < len && d[n] != 0) ++n;
      return "\"" + jsonEscape(cp1252ToUtf8(d, n)) + "\"";
    }
    default: return {};
  }
}

// Read one leaf's value; append `"path":<json>` to out. Returns false only on a
// transport-level failure (a per-symbol error is skipped, not fatal).
bool readLeaf(ClientContext& ctx, Leaf& lf, std::ostringstream& out,
              bool& first) {
  if (!ensureHandle(ctx, lf)) return true;  // skip unresolved
  if (lf.size > kMaxLeafBytes) return true;  // not a scalar this bridge reads
  std::vector<uint8_t> buf(lf.size > 0 ? lf.size : 4);
  unsigned long read = 0;
  long err = AdsSyncReadReqEx2(ctx.port, &ctx.server, kSymValByHnd, lf.handle,
                               static_cast<uint32_t>(buf.size()), buf.data(),
                               &read);
  if (err) {
    lf.handle = 0;  // stale handle (online change) -> re-resolve next time
    return true;
  }
  std::string encoded =
      encodeScalar(lf.adsType, buf.data(), std::min<size_t>(read, buf.size()));
  if (encoded.empty()) return true;  // undecodable -> skip
  if (!first) out << ',';
  first = false;
  out << '"' << jsonEscape(lf.path) << "\":" << encoded;
  return true;
}

// Sum-read the given leaves, appending "path":value pairs, in chunks of
// kSumChunk. Returns false if the sum service is unavailable or answers short
// (the caller then per-reads), before anything was appended.
bool sumReadChunk(ClientContext& ctx, const std::vector<Leaf*>& leaves,
                  size_t base, size_t count, std::string& out, bool& first) {
  const uint32_t n = static_cast<uint32_t>(count);
  // Request: n x {iGroup, iOffs=handle, length}
  std::vector<uint8_t> req(static_cast<size_t>(n) * 12);
  size_t totalData = 0;
  for (uint32_t i = 0; i < n; ++i) {
    const Leaf* lf = leaves[base + i];
    const uint32_t ig = kSymValByHnd, io = lf->handle,
                   ln = lf->size ? lf->size : 4;
    if (ln > kMaxLeafBytes) return false;
    std::memcpy(&req[i * 12 + 0], &ig, 4);
    std::memcpy(&req[i * 12 + 4], &io, 4);
    std::memcpy(&req[i * 12 + 8], &ln, 4);
    totalData += ln;
  }
  const size_t expected = static_cast<size_t>(n) * 4 + totalData;
  if (expected > UINT32_MAX) return false;
  std::vector<uint8_t> resp(expected);
  unsigned long read = 0;
  long err = AdsSyncReadWriteReqEx2(ctx.port, &ctx.server, kSumRead, n,
                                    static_cast<uint32_t>(resp.size()), resp.data(),
                                    static_cast<uint32_t>(req.size()), req.data(),
                                    &read);
  // A short reply cannot be split into the requested blocks.
  if (err || read < expected) return false;
  const uint8_t* codes = resp.data();
  const uint8_t* data = resp.data() + static_cast<size_t>(n) * 4;
  size_t off = 0;
  for (uint32_t i = 0; i < n; ++i) {
    Leaf* lf = leaves[base + i];
    uint32_t code;
    std::memcpy(&code, codes + i * 4, 4);
    const uint32_t ln = lf->size ? lf->size : 4;
    if (code == 0) {
      std::string enc = encodeScalar(lf->adsType, data + off, ln);
      if (!enc.empty()) {
        if (!first) out += ',';
        first = false;
        out += '"';
        out += jsonEscape(lf->path);
        out += "\":";
        out += enc;
      }
    } else {
      lf->handle = 0;  // stale -> re-resolve next discovery
    }
    off += ln;
  }
  return true;
}

bool sumRead(ClientContext& ctx, const std::vector<Leaf*>& leaves,
             std::ostringstream& out, bool& first) {
  if (leaves.empty()) return true;
  std::string values;
  bool f = first;
  for (size_t base = 0; base < leaves.size(); base += kSumChunk) {
    const size_t count = std::min<size_t>(kSumChunk, leaves.size() - base);
    if (!sumReadChunk(ctx, leaves, base, count, values, f)) return false;
  }
  out << values;
  first = f;
  return true;
}

// Resolve value handles for every leaf that lacks one in ONE round trip, via the
// sum ReadWrite of SYM_HNDBYNAME (0xF082). Without this, a large on-demand read
// (e.g. the whole fieldbus topology) would issue one SYM_HNDBYNAME per leaf —
// thousands of sequential round trips that stall the worker for tens of seconds.
// On any failure the leaf keeps handle 0 and the per-symbol ensureHandle() path
// still resolves it, so this is a pure fast-path.
void batchEnsureHandles(ClientContext& ctx, const std::vector<Leaf*>& leaves) {
  std::vector<Leaf*> todo;
  for (auto* lf : leaves) if (!lf->handle) todo.push_back(lf);
  if (todo.empty()) return;
  // Resolve in CHUNKS under a wall-clock budget. One giant ~2670-entry sum-call
  // is uninterruptible: on a slow/remote PLC (or while its symbol pool grows)
  // it can run well past the caller's bound, so the Dart side kills the worker
  // isolate — and a killed isolate never runs its native teardown, leaking the
  // whole handle set + AMS port. Chunking keeps each native call short and the
  // budget makes the function return promptly (partial is fine; a healthy PLC
  // resolves all handles well under the budget), so the isolate stays
  // responsive and closePort()/releaseHandles() can run on failure.
  constexpr uint32_t kChunk = 200;
  constexpr auto kBudget = std::chrono::milliseconds(5000);
  const auto start = std::chrono::steady_clock::now();
  auto push32 = [](std::vector<uint8_t>& b, uint32_t v) {
    const uint8_t* p = reinterpret_cast<const uint8_t*>(&v);
    b.insert(b.end(), p, p + 4);
  };
  for (size_t base = 0; base < todo.size(); base += kChunk) {
    if (std::chrono::steady_clock::now() - start > kBudget) return;  // budget hit
    const uint32_t n = static_cast<uint32_t>(
        std::min<size_t>(kChunk, todo.size() - base));
    // Write: n x {iGroup=SYM_HNDBYNAME, iOffs=0, readLen=4, writeLen=nameLen},
    // then the names concatenated. Reply: n x {errorCode, readLength} + handles.
    std::vector<uint8_t> wbuf;
    for (uint32_t i = 0; i < n; ++i) {
      Leaf* lf = todo[base + i];
      push32(wbuf, kSymHndByName);
      push32(wbuf, 0);
      push32(wbuf, 4);
      push32(wbuf, static_cast<uint32_t>(lf->symbol.size()));
    }
    for (uint32_t i = 0; i < n; ++i) {
      Leaf* lf = todo[base + i];
      wbuf.insert(wbuf.end(), lf->symbol.begin(), lf->symbol.end());
    }
    std::vector<uint8_t> rbuf(static_cast<size_t>(n) * 8 + static_cast<size_t>(n) * 4);
    unsigned long read = 0;
    long err = AdsSyncReadWriteReqEx2(ctx.port, &ctx.server, kSumHndByName, n,
                                      static_cast<uint32_t>(rbuf.size()), rbuf.data(),
                                      static_cast<uint32_t>(wbuf.size()), wbuf.data(),
                                      &read);
    // Service unsupported, or a reply too short for its own headers: the
    // per-symbol fallback resolves these leaves instead.
    const size_t received = std::min<size_t>(read, rbuf.size());
    const size_t headers = static_cast<size_t>(n) * 8;
    if (err || received < headers) return;
    const uint8_t* hdr = rbuf.data();
    const uint8_t* data = rbuf.data() + headers;
    const size_t dataBytes = received - headers;
    size_t off = 0;
    for (uint32_t i = 0; i < n; ++i) {
      uint32_t code = 0, len = 0;
      std::memcpy(&code, hdr + i * 8, 4);
      std::memcpy(&len, hdr + i * 8 + 4, 4);
      if (len > dataBytes - off) break;  // the rest of this reply is not there
      if (code == 0 && len >= 4) {
        uint32_t h = 0;
        std::memcpy(&h, data + off, 4);
        todo[base + i]->handle = h;
      }
      off += len;
    }
  }
}

// Runs [body] for the context behind [handle]; an exception (an allocation a
// PLC reply made impossible, a container error) becomes [fallback] and a last
// error instead of unwinding across the C ABI into the Dart isolate, which
// would terminate the process.
template <typename R, typename F>
R guarded(void* handle, R fallback, F body) {
  auto* ctx = static_cast<ClientContext*>(handle);
  if (!ctx) return fallback;
  try {
    return body(ctx);
  } catch (const std::exception& e) {
    try { ctx->lastError = std::string("internal error: ") + e.what(); } catch (...) {}
  } catch (...) {
    try { ctx->lastError = "internal error"; } catch (...) {}
  }
  return fallback;
}

char* dup(const std::string& s) {
  char* r = static_cast<char*>(std::malloc(s.size() + 1));
  if (r) std::memcpy(r, s.c_str(), s.size() + 1);
  return r;
}

}  // namespace

extern "C" {

FrkAdsHandle frk_ads_create(void) {
  try {
    return new ClientContext();
  } catch (...) {
    return nullptr;
  }
}

void frk_ads_destroy(FrkAdsHandle handle) {
  auto* ctx = static_cast<ClientContext*>(handle);
  if (!ctx) return;
  try {
    ctx->closePort();  // releases the port's value handles
  } catch (...) {
  }
  delete ctx;
}

// "a.b.c.d.e.f", each octet 0..255, nothing after the last one.
static bool parseNetId(const char* text, uint8_t out[6]) {
  if (!text) return false;
  const char* p = text;
  for (int i = 0; i < 6; ++i) {
    if (*p < '0' || *p > '9') return false;
    unsigned v = 0;
    int digits = 0;
    while (*p >= '0' && *p <= '9') {
      v = v * 10 + static_cast<unsigned>(*p - '0');
      if (++digits > 3 || v > 255) return false;
      ++p;
    }
    out[i] = static_cast<uint8_t>(v);
    if (i < 5) {
      if (*p != '.') return false;
      ++p;
    }
  }
  return *p == '\0';
}

static int32_t connectImpl(ClientContext* ctx, const char* ams_net_id,
                    uint16_t ams_port) {
  ctx->lastError.clear();
  // A failed reconnect must not look connected on a closed port.
  ctx->connected = false;
  // The Dart worker reuses one ClientContext across reconnects and re-issues
  // `connect` on the SAME context. closePort() releases the held value
  // handles explicitly (a routed target does not always reclaim them on port
  // close) and then closes the port, so a reconnect can never orphan the prior
  // handle set on the PLC symbol server (CAdsWatchServerR0 "no more handles").
  ctx->closePort();
  ctx->leaves.clear();
  ctx->leafByPath.clear();
  ctx->unpublished.clear();
  ctx->unresolved.clear();
  ctx->publishedRoots.clear();
  ctx->discovered = false;
  uint8_t net[6] = {0};
  if (!parseNetId(ams_net_id, net)) {
    ctx->lastError = std::string("bad AmsNetId: ") + (ams_net_id ? ams_net_id : "");
    return 0;
  }
  ctx->port = AdsPortOpenEx();
  if (!ctx->port) { ctx->lastError = "AdsPortOpenEx failed"; return 0; }
  for (int i = 0; i < 6; ++i) ctx->server.netId.b[i] = net[i];
  ctx->server.port = ams_port;
  // Bound every subsequent ADS round trip. This shortens (though does not always
  // fully cap) a hang to an unreachable/black-holed target; the Dart client also
  // bounds each call and kills the isolate on timeout, which is the reliable
  // guard. We deliberately do NOT probe with ReadState here: a PLC runtime port
  // (851/854) does not answer ReadState (returns ADSERR_TARGETPORTNOTFOUND) even
  // when it is perfectly reachable, so a probe would false-negative live PLCs.
  AdsSyncSetTimeoutEx(ctx->port, kAdsTimeoutMs);
  ctx->connected = true;
  return 1;
}

int32_t frk_ads_connect(FrkAdsHandle handle, const char* ams_net_id,
                        uint16_t ams_port) {
  return guarded(handle, 0, [&](ClientContext* ctx) {
    return connectImpl(ctx, ams_net_id, ams_port);
  });
}

void frk_ads_disconnect(FrkAdsHandle handle) {
  guarded(handle, 0, [](ClientContext* ctx) {
    ctx->connected = false;
    ctx->discovered = false;
    ctx->closePort();  // releases the port's value handles, then closes it
    return 0;
  });
}

int32_t frk_ads_is_connected(FrkAdsHandle handle) {
  auto* ctx = static_cast<ClientContext*>(handle);
  return (ctx && ctx->connected) ? 1 : 0;
}

const char* frk_ads_last_error(FrkAdsHandle handle) {
  auto* ctx = static_cast<ClientContext*>(handle);
  return ctx ? ctx->lastError.c_str() : "";
}

static char* frk_ads_snapshot_json_impl(FrkAdsHandle handle) {
  auto* ctx = static_cast<ClientContext*>(handle);
  if (!ctx || !ctx->connected) return nullptr;
  ctx->lastError.clear();
  if (!ctx->discovered && !discover(*ctx)) return nullptr;

  std::ostringstream values;
  std::ostringstream paths;
  bool firstV = true, firstP = true;
  // Build the path list (all leaves) and the fast set (non-excluded, handle-
  // resolved). Ensure handles first so the sum-read has valid offsets.
  std::vector<Leaf*> fast;
  for (auto& lf : ctx->leaves) {
    if (!firstP) paths << ',';
    firstP = false;
    paths << '"' << jsonEscape(lf.path) << '"';
    if (ctx->excluded.count(lf.path)) continue;  // on-demand: not cyclic
    fast.push_back(&lf);
  }
  // Resolve all handles in one round trip (per-symbol fallback for stragglers),
  // then keep only the resolved leaves for the sum-read.
  batchEnsureHandles(*ctx, fast);
  std::vector<Leaf*> ready;
  ready.reserve(fast.size());
  for (auto* lf : fast)
    if (lf->handle || ensureHandle(*ctx, *lf)) ready.push_back(lf);
  fast.swap(ready);
  // One round trip for the whole fast set; per-symbol fallback if unsupported.
  if (!sumRead(*ctx, fast, values, firstV)) {
    firstV = true;
    values.str("");
    for (auto* lf : fast) readLeaf(*ctx, *lf, values, firstV);
  }
  std::ostringstream doc;
  doc << "{\"protocol\":\"fraktal.opcua.snapshot.v1\",\"nodeCount\":"
      << ctx->leaves.size()
      << ",\"truncated\":" << (ctx->leaves.size() >= kMaxLeaves ? "true" : "false")
      << ",\"rootChildren\":[\"4:PLC1(Object)\"]"
      << ",\"namespaces\":[\"http://opcfoundation.org/UA/\",\"urn:BeckhoffAutomation:Ua:PLC1\"]"
      << ",\"paths\":[" << paths.str() << "]"
      << ",\"values\":{" << values.str() << "}}";
  return dup(doc.str());
}

static char* frk_ads_read_values_json_impl(FrkAdsHandle handle, const char* paths) {
  auto* ctx = static_cast<ClientContext*>(handle);
  if (!ctx || !ctx->connected) return nullptr;
  if (!ctx->discovered && !discover(*ctx)) return nullptr;
  std::ostringstream values;
  bool first = true;
  if (paths) {
    // Collect the requested leaves, then resolve handles + read values in bulk.
    // A large scope (e.g. the fieldbus topology, ~thousands of leaves) is served
    // in ~2 round trips instead of one-per-leaf, so activating the fieldbus page
    // no longer stalls the worker.
    std::vector<Leaf*> want;
    std::string blob(paths);
    size_t start = 0;
    while (start <= blob.size()) {
      size_t nl = blob.find('\n', start);
      std::string path = blob.substr(start, nl == std::string::npos ? std::string::npos : nl - start);
      if (!path.empty()) {
        if (Leaf* lf = findLeaf(*ctx, path)) want.push_back(lf);
      }
      if (nl == std::string::npos) break;
      start = nl + 1;
    }
    batchEnsureHandles(*ctx, want);
    std::vector<Leaf*> ready;
    ready.reserve(want.size());
    for (auto* lf : want)
      if (lf->handle || ensureHandle(*ctx, *lf)) ready.push_back(lf);
    if (!sumRead(*ctx, ready, values, first)) {
      first = true;
      values.str("");
      for (auto* lf : ready) readLeaf(*ctx, *lf, values, first);
    }
  }
  std::ostringstream doc;
  doc << "{\"values\":{" << values.str() << "}}";
  return dup(doc.str());
}

static int32_t frk_ads_set_excluded_paths_impl(FrkAdsHandle handle, const char* paths) {
  auto* ctx = static_cast<ClientContext*>(handle);
  if (!ctx) return 0;
  ctx->excluded.clear();
  if (paths) {
    std::string blob(paths);
    size_t start = 0;
    while (start <= blob.size()) {
      size_t nl = blob.find('\n', start);
      std::string path = blob.substr(start, nl == std::string::npos ? std::string::npos : nl - start);
      if (!path.empty()) ctx->excluded.insert(path);
      if (nl == std::string::npos) break;
      start = nl + 1;
    }
  }
  return 1;
}

// --- writes: resolve the leaf handle by path and write by handle ---
namespace {
enum class WriteKind { boolean, int32, uint32, int64, real64, text };

// Whether a value of [kind] and [len] bytes may be written to [lf] as is: the
// leaf's own type and size, so a write can never overrun or half-fill it.
bool writeFits(const Leaf& lf, WriteKind kind, uint32_t len) {
  switch (kind) {
    case WriteKind::boolean:
      return (lf.adsType == ADST_BIT || lf.adsType == ADST_UINT8 ||
              lf.adsType == ADST_INT8) && lf.size == 1;
    case WriteKind::int32:
      return lf.adsType == ADST_INT32 && lf.size == 4;
    case WriteKind::uint32:
      return lf.adsType == ADST_UINT32 && lf.size == 4;
    case WriteKind::int64:
      return (lf.adsType == ADST_INT64 || lf.adsType == ADST_UINT64) &&
             lf.size == 8;
    case WriteKind::real64:
      return lf.adsType == ADST_REAL64 && lf.size == 8;
    case WriteKind::text:
      // The terminator is part of [len]; STRING(n) holds n characters + NUL.
      return lf.adsType == ADST_STRING && len <= lf.size;
  }
  return false;
}

int32_t writeByPath(ClientContext* ctx, const char* path, const void* data,
                    uint32_t len, WriteKind kind) {
  if (!ctx || !ctx->connected || !path) return 0;
  Leaf* found = findLeaf(*ctx, path);
  if (!found) {
    ctx->lastError = std::string("unknown path: ") + path;
    return 0;
  }
  Leaf& lf = *found;
  if (!writeFits(lf, kind, len)) {
    ctx->lastError = std::string("value does not fit ") + path;
    return 0;
  }
  if (!ensureHandle(*ctx, lf)) return 0;
  long err = AdsSyncWriteReqEx(ctx->port, &ctx->server, kSymValByHnd, lf.handle,
                               len, const_cast<void*>(data));
  if (err) {
    lf.handle = 0;  // possibly stale (online change): resolve again next time
    ctx->lastError = "write failed: " + std::to_string(err);
    return 0;
  }
  return 1;
}
}  // namespace

int32_t frk_ads_write_bool(FrkAdsHandle h, const char* p, int32_t v) {
  uint8_t b = v ? 1 : 0;
  return guarded(h, 0, [&](ClientContext* ctx) {
    return writeByPath(ctx, p, &b, 1, WriteKind::boolean);
  });
}
int32_t frk_ads_write_int32(FrkAdsHandle h, const char* p, int32_t v) {
  return guarded(h, 0, [&](ClientContext* ctx) {
    return writeByPath(ctx, p, &v, 4, WriteKind::int32);
  });
}
int32_t frk_ads_write_uint32(FrkAdsHandle h, const char* p, uint32_t v) {
  return guarded(h, 0, [&](ClientContext* ctx) {
    return writeByPath(ctx, p, &v, 4, WriteKind::uint32);
  });
}
int32_t frk_ads_write_int64(FrkAdsHandle h, const char* p, int64_t v) {
  return guarded(h, 0, [&](ClientContext* ctx) {
    return writeByPath(ctx, p, &v, 8, WriteKind::int64);
  });
}
int32_t frk_ads_write_double(FrkAdsHandle h, const char* p, double v) {
  return guarded(h, 0, [&](ClientContext* ctx) {
    return writeByPath(ctx, p, &v, 8, WriteKind::real64);
  });
}
int32_t frk_ads_write_string(FrkAdsHandle h, const char* p, const char* v) {
  const char* s = v ? v : "";
  const size_t n = std::strlen(s) + 1;
  return guarded(h, 0, [&](ClientContext* ctx) {
    if (n > kMaxLeafBytes) {
      // Say why, like every other refusal: frk_ads_last_error is read next.
      ctx->lastError = "String value is longer than a published leaf";
      return 0;
    }
    return writeByPath(ctx, p, s, static_cast<uint32_t>(n), WriteKind::text);
  });
}

char* frk_ads_snapshot_json(FrkAdsHandle handle) {
  return guarded<char*>(handle, nullptr, [&](ClientContext*) {
    return frk_ads_snapshot_json_impl(handle);
  });
}

char* frk_ads_read_values_json(FrkAdsHandle handle, const char* paths) {
  return guarded<char*>(handle, nullptr, [&](ClientContext*) {
    return frk_ads_read_values_json_impl(handle, paths);
  });
}

int32_t frk_ads_set_excluded_paths(FrkAdsHandle handle, const char* paths) {
  return guarded(handle, 0, [&](ClientContext*) {
    return frk_ads_set_excluded_paths_impl(handle, paths);
  });
}

void frk_ads_free_string(char* value) { std::free(value); }

}  // extern "C"
