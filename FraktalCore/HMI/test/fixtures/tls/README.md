# Ephemeral loopback TLS test identities

The tests in `test/s7web_direct_test.dart` generate a new self-signed RSA
certificate and private key for each TLS test group in a unique system-temp
folder. The key is never committed, and the folder is removed at teardown.
The acceptance and rejection assertions use the generated certificate's actual
SHA-256 fingerprint; fixed fingerprint strings elsewhere are format test vectors.

Install OpenSSL on PATH or set `FRAKTAL_TEST_OPENSSL` to its executable.
On Windows the helper also checks the standard Git for Windows OpenSSL paths.
Linux CI images must provide OpenSSL. A missing or failed generator is a test
failure rather than an unreported skip.

These identities serve loopback HTTPS tests only. They must not be installed
on a PLC, gateway or production proxy. No shared private-key fixture is needed.
