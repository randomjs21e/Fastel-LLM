// Hand-written FFI bindings for the FastelCore C ABI (engine/include/fastel.h).
//
// These are deliberately kept in sync with the header by hand: the ABI is small,
// stable, and every field here maps 1:1 to a struct in the header. When the
// header changes, update this file and `fastel_core_test.dart` together.
//
// The `C`/`D` typedef pairs are an implementation detail of `dart:ffi`.
// ignore_for_file: library_private_types_in_public_api

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Library handle shared by every isolate that talks to the engine.
///
/// `DynamicLibrary.open` is cheap and reference-counted by the loader, so the
/// worker isolate opens its own handle rather than passing pointers around.
DynamicLibrary openFastelLibrary() {
  const name = 'fastel_core';
  if (Platform.isMacOS || Platform.isIOS) {
    return DynamicLibrary.open('$name.framework/$name');
  }
  if (Platform.isAndroid || Platform.isLinux) {
    return DynamicLibrary.open('lib$name.so');
  }
  if (Platform.isWindows) {
    return DynamicLibrary.open('$name.dll');
  }
  throw UnsupportedError('FastelCore does not support ${Platform.operatingSystem}');
}

/// Values returned by the C ABI.
abstract final class FastelStatus {
  static const int ok = 0;
  static const int invalidArg = 1;
  static const int io = 2;
  static const int model = 3;
  static const int outOfMemory = 4;
  static const int context = 5;
  static const int cancelled = 6;
  static const int unsupported = 7;
  static const int internal = 8;

  static String describe(int code) => switch (code) {
        ok => 'ok',
        invalidArg => 'invalid argument',
        io => 'I/O error',
        model => 'invalid or unsupported model file',
        outOfMemory => 'not enough memory for this model',
        context => 'context window exceeded or evaluation failed',
        cancelled => 'cancelled',
        unsupported => 'unsupported by this build',
        _ => 'internal error',
      };
}

/// `fastel_kv_type`
abstract final class KvType {
  static const int auto = -1;
  static const int f16 = 0;
  static const int q8_0 = 1;
  static const int q4_0 = 2;
}

final class FastelConfigNative extends Struct {
  @Int32()
  external int abiVersion;
  @Int32()
  external int nThreads;
  @Int32()
  external int nGpuLayers;
  @Int32()
  external int nCtx;
  @Int32()
  external int nBatch;
  @Int32()
  external int nUbatch;
  @Int32()
  external int useMmap;
  @Int32()
  external int useMlock;
  @Int32()
  external int flashAttn;
  @Int32()
  external int kvType;
  @Int32()
  external int nCpuMoe;
  @Int32()
  external int seed;
  @Size()
  external int hotExpertBytes;
  @Int32()
  external int memoryBudgetMb;
  @Int32()
  external int reuseCache;
  @Int32()
  external int thinking;
  @Int32()
  external int moeCacheMb;
  @Float()
  external double moeCacheCpuShare;
  @Int32()
  external int specNgram;
}

final class FastelModelInfoNative extends Struct {
  @Array(64)
  external Array<Uint8> arch;
  @Int32()
  external int nLayer;
  @Int32()
  external int nEmbd;
  @Int32()
  external int nHead;
  @Int32()
  external int nHeadKv;
  @Int32()
  external int nExpert;
  @Int32()
  external int nExpertUsed;
  @Int32()
  external int nCtxTrain;
  @Size()
  external int fileBytes;
  @Size()
  external int denseBytes;
  @Size()
  external int expertBytes;
  @Int32()
  external int nCtx;
  @Int32()
  external int nGpuLayers;
  @Int32()
  external int nCpuMoe;
  @Size()
  external int hotExpertBytes;
  @Int32()
  external int fullResidency;
}

final class FastelMessageNative extends Struct {
  external Pointer<Utf8> role;
  external Pointer<Utf8> content;
}

final class FastelSamplingNative extends Struct {
  @Float()
  external double temperature;
  @Float()
  external double topP;
  @Float()
  external double minP;
  @Float()
  external double repeatPenalty;
  @Int32()
  external int topK;
  @Int32()
  external int maxTokens;
  @Int32()
  external int seed;
}

final class FastelBenchNative extends Struct {
  @Double()
  external double ttftMs;
  @Double()
  external double decodeTps;
  @Double()
  external double prefillTps;
  @Int32()
  external int nPrompt;
  @Int32()
  external int nGenerated;
  @Size()
  external int rssPeakBytes;
  @Double()
  external double hotHitRate;
}

final class FastelMemoryNative extends Struct {
  @Size()
  external int rssBytes;
  @Size()
  external int hotBytes;
  @Size()
  external int hotExperts;
  @Size()
  external int hotHits;
  @Size()
  external int hotMisses;
  @Size()
  external int flashReadBytes;
  @Size()
  external int wsLimitBytes;
}

final class FastelDeviceNative extends Struct {
  @Size()
  external int ramTotalBytes;
  @Size()
  external int ramAvailableBytes;
  @Size()
  external int storageFreeBytes;
  @Int32()
  external int cpuCores;
  @Int32()
  external int pageSizeBytes;
  @Int32()
  external int platform;
  @Int32()
  external int sdkInt;
  @Uint32()
  external int features;
}

typedef _EnginePtr = Pointer<Void>;

// --- typedef pairs -----------------------------------------------------------

typedef _VersionC = Pointer<Utf8> Function();
typedef _VersionD = Pointer<Utf8> Function();

typedef _CreateC = _EnginePtr Function(
    Pointer<FastelConfigNative>, Pointer<Void>, Pointer<Void>);
typedef _CreateD = _EnginePtr Function(
    Pointer<FastelConfigNative>, Pointer<Void>, Pointer<Void>);

typedef _DestroyC = Void Function(_EnginePtr);
typedef _DestroyD = void Function(_EnginePtr);

typedef _ProbeC = Int32 Function(Pointer<Utf8>, Pointer<FastelModelInfoNative>);
typedef _ProbeD = int Function(Pointer<Utf8>, Pointer<FastelModelInfoNative>);

typedef _PlanC = Int32 Function(
    Pointer<Utf8>, Pointer<FastelConfigNative>, Pointer<FastelModelInfoNative>);
typedef _PlanD = int Function(
    Pointer<Utf8>, Pointer<FastelConfigNative>, Pointer<FastelModelInfoNative>);

typedef _LoadC = Int32 Function(_EnginePtr, Pointer<Utf8>);
typedef _LoadD = int Function(_EnginePtr, Pointer<Utf8>);

typedef TokenCbC = Int32 Function(Pointer<Uint8>, Int32, Pointer<Void>);

typedef _ChatC = Int32 Function(
    _EnginePtr,
    Pointer<FastelMessageNative>,
    Int32,
    Pointer<FastelSamplingNative>,
    Pointer<NativeFunction<TokenCbC>>,
    Pointer<Void>);
typedef _ChatD = int Function(
    _EnginePtr,
    Pointer<FastelMessageNative>,
    int,
    Pointer<FastelSamplingNative>,
    Pointer<NativeFunction<TokenCbC>>,
    Pointer<Void>);

typedef _ResetC = Int32 Function(_EnginePtr);
typedef _ResetD = int Function(_EnginePtr);

typedef _SetDraftC = Int32 Function(_EnginePtr, Pointer<Utf8>, Int32);
typedef _SetDraftD = int Function(_EnginePtr, Pointer<Utf8>, int);

typedef _CancelC = Void Function(_EnginePtr);
typedef _CancelD = void Function(_EnginePtr);

typedef _BenchC = Int32 Function(_EnginePtr, Int32, Pointer<FastelBenchNative>);
typedef _BenchD = int Function(_EnginePtr, int, Pointer<FastelBenchNative>);

typedef _LastErrorC = Pointer<Utf8> Function(_EnginePtr);
typedef _LastErrorD = Pointer<Utf8> Function(_EnginePtr);

typedef _MemoryC = Int32 Function(_EnginePtr, Pointer<FastelMemoryNative>);
typedef _MemoryD = int Function(_EnginePtr, Pointer<FastelMemoryNative>);

typedef _DeviceC = Int32 Function(Pointer<Utf8>, Pointer<FastelDeviceNative>);
typedef _DeviceD = int Function(Pointer<Utf8>, Pointer<FastelDeviceNative>);

/// Thin binding object. Cheap to construct; one per isolate.
final class FastelBindings {
  FastelBindings(this._lib);

  final DynamicLibrary _lib;

  late final _VersionD version = _lib
      .lookupFunction<_VersionC, _VersionD>('fastel_version');

  late final _CreateD create =
      _lib.lookupFunction<_CreateC, _CreateD>('fastel_create');

  late final _DestroyD destroy =
      _lib.lookupFunction<_DestroyC, _DestroyD>('fastel_destroy');

  late final _ProbeD probe =
      _lib.lookupFunction<_ProbeC, _ProbeD>('fastel_probe');

  late final _PlanD plan = _lib.lookupFunction<_PlanC, _PlanD>('fastel_plan');

  late final _LoadD load = _lib.lookupFunction<_LoadC, _LoadD>('fastel_load');

  late final _ChatD chat = _lib.lookupFunction<_ChatC, _ChatD>('fastel_chat');

  late final _ResetD reset =
      _lib.lookupFunction<_ResetC, _ResetD>('fastel_reset');

  late final _SetDraftD setDraftModel =
      _lib.lookupFunction<_SetDraftC, _SetDraftD>('fastel_set_draft_model');

  late final _CancelD cancel =
      _lib.lookupFunction<_CancelC, _CancelD>('fastel_cancel');

  late final _BenchD benchmark =
      _lib.lookupFunction<_BenchC, _BenchD>('fastel_benchmark');

  late final _LastErrorD lastError =
      _lib.lookupFunction<_LastErrorC, _LastErrorD>('fastel_last_error');

  late final _MemoryD memory =
      _lib.lookupFunction<_MemoryC, _MemoryD>('fastel_memory_stats');

  late final _DeviceD deviceInfo =
      _lib.lookupFunction<_DeviceC, _DeviceD>('fastel_device_info');
}
