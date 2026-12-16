/// Asks Windows to build a certificate's chain, which makes it download a
/// root certificate it trusts but hasn't stored yet (#543).
///
/// Windows fetches many of the roots it trusts only when its own TLS first
/// needs one. Dart's TLS reads the roots already in the store and never asks
/// for the rest, so on a fresh PC it rejects servers that Windows would accept.
/// `CertGetCertificateChain` with network retrieval (its default) fetches the
/// missing intermediates and roots into the store. It decides nothing about
/// trust here: Dart still verifies the server against the store afterwards.
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

const _x509AsnEncoding = 0x1;
const _pkcs7AsnEncoding = 0x10000;

// CERT_CHAIN_PARA on 64-bit Windows: cbSize, RequestedUsage.dwType,
// RequestedUsage.Usage.cUsageIdentifier, padding, then the usage pointer.
// Left zeroed, it asks for no particular usage.
const _chainParaSize = 24;

typedef _CreateNative = Pointer<Void> Function(Uint32, Pointer<Uint8>, Uint32);
typedef _Create = Pointer<Void> Function(int, Pointer<Uint8>, int);
typedef _GetChainNative = Int32 Function(
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Uint8>,
  Uint32,
  Pointer<Void>,
  Pointer<Pointer<Void>>,
);
typedef _GetChain = int Function(
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Uint8>,
  int,
  Pointer<Void>,
  Pointer<Pointer<Void>>,
);
typedef _FreeNative = Int32 Function(Pointer<Void>);
typedef _Free = int Function(Pointer<Void>);
typedef _FreeChainNative = Void Function(Pointer<Void>);
typedef _FreeChain = void Function(Pointer<Void>);

/// Builds the chain of the DER-encoded [certificate] with Windows'
/// CryptoAPI, fetching what the chain is missing. Blocks until done, which
/// can take a few seconds, so call it off the UI isolate. Returns false when
/// Windows couldn't read the certificate or build a chain at all; true says
/// nothing about whether the chain is trusted.
bool warmWindowsRootFor(Uint8List certificate) {
  final crypt32 = DynamicLibrary.open('crypt32.dll');
  final create = crypt32.lookupFunction<_CreateNative, _Create>(
    'CertCreateCertificateContext',
  );
  final getChain = crypt32.lookupFunction<_GetChainNative, _GetChain>(
    'CertGetCertificateChain',
  );
  final freeChain = crypt32.lookupFunction<_FreeChainNative, _FreeChain>(
    'CertFreeCertificateChain',
  );
  final freeCertificate = crypt32.lookupFunction<_FreeNative, _Free>(
    'CertFreeCertificateContext',
  );

  final der = calloc<Uint8>(certificate.length);
  final para = calloc<Uint8>(_chainParaSize);
  final chain = calloc<Pointer<Void>>();
  try {
    der.asTypedList(certificate.length).setAll(0, certificate);
    para.cast<Uint32>().value = _chainParaSize;
    final context = create(
      _x509AsnEncoding | _pkcs7AsnEncoding,
      der,
      certificate.length,
    );
    if (context == nullptr) return false;
    try {
      // The default chain engine of the current user, no time (now), no
      // extra store, no flags.
      final built = getChain(
        nullptr,
        context,
        nullptr,
        nullptr,
        para,
        0,
        nullptr,
        chain,
      );
      if (built == 0) return false;
      freeChain(chain.value);
      return true;
    } finally {
      freeCertificate(context);
    }
  } finally {
    calloc.free(der);
    calloc.free(para);
    calloc.free(chain);
  }
}
