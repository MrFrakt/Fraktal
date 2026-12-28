library;

import 'dart:io';

import 'package:fraktal_cluster/fraktal_cluster_io.dart';

import 'hmi_data_dir_io.dart';

export 'package:fraktal_cluster/fraktal_cluster_io.dart' show FileMediaStore;

/// The media store sits in the machine-local data folder, not the roaming
/// one: up to the quota of photos and video must not travel with a Windows
/// roaming profile.
MediaStore createMediaStore(
        {int quotaBytes = MediaLimits.defaultQuotaBytes}) =>
    FileMediaStore(
        Directory(
            '${hmiLocalDataDirectory().path}${Platform.pathSeparator}media'),
        quotaBytes: quotaBytes);
