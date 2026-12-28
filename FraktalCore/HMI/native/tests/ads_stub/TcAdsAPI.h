// Signatures of the TcAdsDll calls the bridge makes; the test supplies them.
#pragma once
#include "TcAdsDef.h"

long AdsPortOpenEx();
long AdsPortCloseEx(long port);
long AdsSyncSetTimeoutEx(long port, long ms);
long AdsSyncReadReqEx2(long port, AmsAddr* server, uint32_t group,
                       uint32_t offset, uint32_t length, void* data,
                       unsigned long* read);
long AdsSyncReadWriteReqEx2(long port, AmsAddr* server, uint32_t group,
                            uint32_t offset, uint32_t readLength, void* readData,
                            uint32_t writeLength, void* writeData,
                            unsigned long* read);
long AdsSyncWriteReqEx(long port, AmsAddr* server, uint32_t group,
                       uint32_t offset, uint32_t length, void* data);
