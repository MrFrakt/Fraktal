// The few names of Beckhoff's TcAdsDef.h that the ADS bridge uses, so its tests
// build without TwinCAT. Values are the public ADS protocol's.
#pragma once
#include <cstdint>

struct AmsNetId { uint8_t b[6]; };
struct AmsAddr { AmsNetId netId; uint16_t port; };

#define ADSIGRP_SYM_HNDBYNAME 0xF003
#define ADSIGRP_SYM_VALBYHND 0xF005
#define ADSIGRP_SYM_RELEASEHND 0xF006
#define ADSIGRP_SYM_INFOBYNAMEEX 0xF009
