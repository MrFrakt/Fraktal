/// Reason codes a controller still publishes under an earlier number.
library;

/// Siemens packages generated before 2026-12 report a lost alarm image as
/// 11001, which is the TwinCAT and TIA code for "clamp not confirmed". The
/// recovery event is told apart by the description key it always carries, and
/// is read as its own code, 2044.
int currentReasonCode(int reasonCode, String description) =>
    reasonCode == 11001 && description == 'std.error.alarmRestoreLost'
        ? 2044
        : reasonCode;
