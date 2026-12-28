library;

import 'package:fraktal_cluster/fraktal_cluster_io.dart';

export 'package:fraktal_cluster/fraktal_cluster_io.dart'
    show NativePeerRuntime, rankAddresses;

PeerRuntime createPeerRuntime() => NativePeerRuntime();
