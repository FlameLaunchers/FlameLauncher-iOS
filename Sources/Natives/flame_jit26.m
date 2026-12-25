//
//  flame_jit26.m
//  iOS 26 디버거 보조 JIT (JIT26).
//
//  AngelAuraMC/Amethyst-iOS 의 Natives/utils.m 에서 이식했다 (GPL-3.0).
//
//  ── 왜 필요한가 ──────────────────────────────────────────────────────────
//  iOS 26 + TXM 기기에서는 프로세스가 자기 힘으로 실행 가능 메모리를 못 얻는다.
//  CS_DEBUGGED 가 서 있어도 마찬가지다 — 직접 재봤다:
//    • mmap(MAP_JIT)         → EPERM
//    • mmap(rwx, MAP_PRIVATE)→ cur=rw- 로 깎임
//    • 코드를 쓴 뒤 mprotect  → cur=r--, max 에서도 x 가 사라짐
//
//  그래서 **디버거가 대신 할당해 준다**. 앱이 `brk` 로 트랩을 걸면 StikDebug 의
//  JIT 스크립트(UniversalJIT26.js)가 gdb-remote `_M<size>,rx` 패킷으로 RX 영역을
//  잡아서 x0 에 돌려준다. 프로세스에는 없는 권한이 디버거에는 있다.
//
//  ── 누가 부르는가 ────────────────────────────────────────────────────────
//  번들 JRE 의 libjvm.dylib 이 **이미 이 규약으로 패치돼 있다**. 바이너리에
//  `brk #0x69` 와 "[JIT26] Got JIT mapping %p from debugger" 문자열이 들어 있다.
//  JVM 은 TXM 여부를 `dlsym(RTLD_DEFAULT, "DeviceHasTXM")` 로 묻고, 없으면
//  환경변수 XNU_HAS_TXM 을 본다. 그래서 호스트인 우리가 그 심볼을 내보내야 한다.
//

#import <Foundation/Foundation.h>
#import <mach/mach.h>
#include <dirent.h>
#include <dlfcn.h>
#include <limits.h>
#include <sys/mman.h>
#include <unistd.h>

#import "FlameNative.h"

// MARK: - 디버거 트랩 (jitcall)
//
// x16 에 명령 번호를 넣고 `brk #0xf00d` 로 디버거를 부른다. 스크립트가 pc 를 4 만큼
// 밀어주므로 트랩 다음 명령으로 정상 복귀한다. 레거시 `brk #0x69` 는 JVM 이 쓰는
// 경로라 반드시 살아 있어야 한다 — Extension 스크립트가 핸들러를 붙여준다.
//
// ⚠️ naked 함수다. 컴파일러가 프롤로그를 넣으면 스크립트가 읽는 레지스터가 틀어진다.

#if !TARGET_OS_SIMULATOR

__attribute__((noinline, optnone, naked))
void *JIT26CreateRegionLegacy(size_t len) {
    asm("brk #0x69 \n"
        "ret");
}

__attribute__((noinline, optnone, naked))
void *JIT26PrepareRegion(void *addr, size_t len) {
    asm("mov x16, #1 \n"
        "brk #0xf00d \n"
        "ret");
}

__attribute__((noinline, optnone, naked))
static void BreakSendJITScript(char *script, size_t len) {
    asm("mov x16, #2 \n"
        "brk #0xf00d \n"
        "ret");
}

__attribute__((noinline, optnone, naked))
void JIT26SetDetachAfterFirstBr(BOOL value) {
    asm("mov x16, #3 \n"
        "brk #0xf00d \n"
        "ret");
}

__attribute__((noinline, optnone, naked))
void JIT26PrepareRegionForPatching(void *addr, size_t size) {
    asm("mov x16, #4 \n"
        "brk #0xf00d \n"
        "ret");
}

#else

// 시뮬레이터에는 코드서명 강제도 TXM 도 없다. 트랩을 걸면 디버거가 없어 그대로 죽는다.
void *JIT26CreateRegionLegacy(size_t len) { return NULL; }
void *JIT26PrepareRegion(void *addr, size_t len) { return addr; }
static void BreakSendJITScript(char *script, size_t len) {}
void JIT26SetDetachAfterFirstBr(BOOL value) {}
void JIT26PrepareRegionForPatching(void *addr, size_t size) {}

#endif

void JIT26SendJITScript(NSString *script) {
    NSCAssert(script, @"스크립트가 nil 이면 안 된다");
    BreakSendJITScript((char *)script.UTF8String, script.length);
}

/// 디버거가 **지금도** 붙어 있는지.
/// CS_DEBUGGED 는 한 번 서면 남지만, JIT 스크립트는 디버거가 살아 있어야 응답한다.
/// getppid() 는 디버거가 붙어 있을 때만 launchd(1) 가 아닌 값을 준다.
BOOL JIT26IsLikelyDebuggerKeepAttached(void) {
    return getppid() != 1;
}

// MARK: - 기기 판정

/// RW 로 잡아 쓴 페이지를 RX 로 넘길 수 있는가.
///
/// ⚠️ `MAP_SHARED` 다. MAP_PRIVATE 로 재면 iOS 가 무조건 x 를 떼서 항상 실패한다
///    (내가 처음에 그렇게 재서 "JIT 불가능" 이라고 잘못 결론냈다).
///    익명 MAP_SHARED 는 Mach 메모리 객체가 뒤에 붙어서 W^X 취급이 다르다.
///    mprotect 를 두 번 부르는 것도 Amethyst 그대로다 — 첫 번째가 조용히 깎이는
///    경우가 있어 두 번 다 성공해야 진짜 된다고 본다.
BOOL DeviceCanCreateRXMap(void) {
    uint32_t *map = mmap(NULL, getpagesize(), PROT_READ | PROT_WRITE,
                         MAP_ANONYMOUS | MAP_SHARED, -1, 0);
    if (map == MAP_FAILED) return NO;
    *map = 0xFFFFFFFF;
    int ret = mprotect(map, getpagesize(), PROT_READ | PROT_EXEC)
            | mprotect(map, getpagesize(), PROT_READ | PROT_EXEC);
    munmap(map, getpagesize());
    return ret == 0;
}

static vm_prot_t flame_currentProt(void *page) {
    vm_address_t addr = (vm_address_t)page;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    return vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO_64,
                        (vm_region_info_t)&info, &count, &object) == KERN_SUCCESS
        ? info.protection : VM_PROT_NONE;
}

/// iOS 17~18 의 libjvm(`get_debug_jit_mapping`)과 **같은 순서**로 한 페이지를 잡아 본다:
/// mmap(r-x) → mprotect(rw-) → 0 으로 채움 → mprotect(r-x).
/// ⚠️ 실행은 하지 않는다. 막힌 페이지를 실행하면 잡을 수 없는 SIGKILL 이 난다.
BOOL DeviceCanSelfMapCodeCache(void) {
    size_t len = (size_t)getpagesize();
    void *map = mmap(NULL, len, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (map == MAP_FAILED) return NO;
    // mprotect 가 성공을 돌려주고도 권한을 조용히 깎을 수 있다 — 쓰기 전에 실제 권한을 본다.
    BOOL ok = mprotect(map, len, PROT_READ | PROT_WRITE) == 0
        && (flame_currentProt(map) & VM_PROT_WRITE);
    if (ok) {
        memset(map, 0, len);
        ok = mprotect(map, len, PROT_READ | PROT_EXEC) == 0
            && (flame_currentProt(map) & VM_PROT_EXECUTE);
    }
    munmap(map, len);
    return ok;
}

static BOOL flame_atLeastOS(NSInteger major) {
    NSOperatingSystemVersion v = { .majorVersion = major, .minorVersion = 0, .patchVersion = 0 };
    return [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:v];
}

/// TXM(Trusted Execution Monitor) 이 있는 기기인가.
/// 26.6 / 27.0 에서는 /private/preboot 를 못 읽어서 칩 ID 로 추정한다 — Amethyst 와 동일.
static BOOL DeviceHasTXMReal(void) {
    DIR *d = opendir("/private/preboot");
    if (!d) {
        NSUInteger (*MGGetSInt64Answer)(NSString *) = dlsym(RTLD_DEFAULT, "MGGetSInt64Answer");
        if (!MGGetSInt64Answer) return flame_atLeastOS(19);
        switch (MGGetSInt64Answer(@"ChipID")) {
            case 0x8020:  // A12
            case 0x8027:  // A12X/Z
                return NO;
            case 0x8030:  // A13
            case 0x8101:  // A14
            case 0x8103:  // M1
                return flame_atLeastOS(27);
            default:
                return flame_atLeastOS(19);
        }
    }

    struct dirent *dir;
    char txmPath[PATH_MAX] = {0};
    while ((dir = readdir(d)) != NULL) {
        if (strlen(dir->d_name) == 96) {
            snprintf(txmPath, sizeof(txmPath),
                     "/private/preboot/%s/usr/standalone/firmware/FUD/Ap,TrustedExecutionMonitor.img4",
                     dir->d_name);
            break;
        }
    }
    closedir(d);
    return txmPath[0] != '\0' && access(txmPath, F_OK) == 0;
}

FlameJITFlags FlameNativeGetJITFlags(BOOL refresh) {
    static FlameJITFlags cachedFlags = 0;
    static dispatch_once_t onceToken;
    if (refresh) onceToken = 0;
    dispatch_once(&onceToken, ^{
        // 디버깅용 강제 지정. Amethyst 와 같은 이름이라 값도 그대로 쓸 수 있다.
        const char *s = getenv("JIT_FLAGS");
        if (s) {
            cachedFlags = (s[0] == '0' && tolower(s[1]) == 'b')
                ? (FlameJITFlags)strtoul(s + 2, NULL, 2)
                : (FlameJITFlags)strtoul(s, NULL, 0);
            NSLog(@"[JIT26] JIT 플래그 강제 지정: 0x%X", cachedFlags);
            return;
        }

        if (flame_atLeastOS(26)) {
            cachedFlags |= FlameJITFlagIsIOS26;
            if (!DeviceCanCreateRXMap()) cachedFlags |= FlameJITFlagForceMirrored;
        }

        if (DeviceHasTXMReal()) cachedFlags |= FlameJITFlagHasTXM;

        // ⚠️ 미러 경로가 필요한지는 **OS 버전이 아니라 실제 능력**으로 정한다.
        //
        //    예전에는 위 iOS 26 블록 안에서만 ForceMirrored 를 켰다. 그런데 TXM 은 26 보다
        //    먼저 왔다 — M2 아이패드(iPadOS 18.6)가 그렇다. 거기서는 TXM=1 인데 미러가
        //    꺼져 있어서 DeviceHasTXM() 이 NO 를 답하고(둘 다 요구한다) JVM 이 평범한
        //    코드 캐시를 잡으러 간다. 그 경로는 MAP_JIT 을 요구하는데 TXM 기기에서는
        //    디버거가 붙어 있어도 EPERM 이라, JVM 이 "Using G1" 직후 조용히 죽었다(실측).
        //    MAP_JIT 이 막혔고 TXM 이 있으면 미러 경로가 유일한 길이다.
        if ((cachedFlags & FlameJITFlagHasTXM) && !FlameNativeCanAllocateJITMemory()) {
            cachedFlags |= FlameJITFlagForceMirrored;
        }

        // ⚠️ 맥('Designed for iPad')에서 ForceMirrored 를 **강제하지 말 것.**
        //
        //    솔깃한 이유가 있다: 맥은 MAP_JIT 을 안 내주고(EINVAL 22, 애드혹으로
        //    allow-jit 을 붙여도 그대로), 그래서 HotSpot 의 기본 코드 캐시 경로가
        //    막혀 JVM 이 사실상 인터프리터로 돈다 — 데이터픽서가 아이폰 293ms 대비
        //    맥에서 60,742ms 였다. 반면 RW→mprotect RX 는 열려 있어서(cur=r-x),
        //    미러 매핑이 딱 맞는 우회로처럼 보인다.
        //
        //    실제로 해보면 죽는다: EXC_BREAKPOINT (code=1).
        //    미러 매핑을 켜면 libjvm 이 **디버거에게** 코드 캐시를 달라고 brk 를 건다.
        //    기기에서는 StikDebug 이 UniversalJIT26.js 로 그 트랩에 답하지만, 맥에는
        //    답해 줄 스크립트가 없다(Xcode 디버거는 그 규약을 모른다).
        //
        //    즉 맥에서는 어느 쪽으로도 JIT 이 안 된다. 인터프리터로 도는 것을
        //    받아들이거나, 맥에서는 이 앱 대신 데스크톱 런처를 쓰는 수밖에 없다.
        NSLog(@"[JIT26] 계산된 JIT 플래그: 0x%X (iOS26=%d mirrored=%d TXM=%d)",
              cachedFlags,
              (cachedFlags & FlameJITFlagIsIOS26) != 0,
              (cachedFlags & FlameJITFlagForceMirrored) != 0,
              (cachedFlags & FlameJITFlagHasTXM) != 0);
    });
    return cachedFlags;
}

BOOL FlameNativeHasJITFlags(FlameJITFlags flags) {
    return (FlameNativeGetJITFlags(NO) & flags) == flags;
}

/// 디버거가 스크립트를 물고 **계속 붙어 있어야** JVM 이 뜨는 기기인가.
///
/// ⚠️ "미러 매핑이 필요하다"(ForceMirrored|HasTXM)와 같은 말이 아니다. 번들 libjvm 의
///    get_debug_jit_mapping 은 OS 버전으로 한 번 더 갈린다(8/17/21/25 전부 확인):
///      iOS 19+(=26+)  brk #0x69 로 디버거에게 RX 영역을 받는다 → 스크립트가 붙어 있어야 한다
///      iOS 17~18      디버거를 **부르지 않고** 스스로 r-x 를 잡는다 → CS_DEBUGGED 만 서 있으면 된다
///
///    v1.6.7 에서 미러 조건을 TXM 전체로 넓히면서 게이트까지 같은 조건을 썼다. 그런데
///    StikDebug 는 iOS 26 미만에서 스크립트를 아예 안 돌리고 붙었다 바로 떨어지므로, A15+/M2+ 의
///    iOS 17.4~18 에서는 JIT 를 켜고 와도 "JIT 가 필요합니다" 에서 영영 못 나갔다.
static const FlameJITFlags kFlameDebuggerScriptFlags =
    FlameJITFlagIsIOS26 | FlameJITFlagForceMirrored | FlameJITFlagHasTXM;

BOOL FlameNativeRequiresDebuggerScript(void) {
    return FlameNativeHasJITFlags(kFlameDebuggerScriptFlags);
}

bool FlameNativeJITGateIsOpen(bool csDebugged, bool debuggerAttached, FlameJITFlags flags) {
    if (!csDebugged) return false;
    if ((flags & kFlameDebuggerScriptFlags) != kFlameDebuggerScriptFlags) return true;
    // CS_DEBUGGED 는 한 번 서면 디버거가 떨어져도 남는다. 스크립트가 필요하면 지금도 붙어 있어야 한다.
    return debuggerAttached;
}

/// ⭐️ libjvm.dylib 이 `dlsym(RTLD_DEFAULT, "DeviceHasTXM")` 로 찾는 심볼.
/// 이게 없으면 JVM 은 XNU_HAS_TXM 환경변수로 폴백하고, 그것도 없으면 잘못된 경로로
/// 가서 코드 캐시를 실행하다 SIGBUS 로 죽는다. 이름을 바꾸면 안 된다.
///
/// ⚠️ 조건이 `requiresTXMWorkaround`(= -XX:+MirrorMappedCodeCache 를 주는 조건)와
///    **반드시 같아야 한다.** 예전에는 TXM 비트만 봤는데, 그러면 "TXM 이라고 답했지만
///    미러 매핑은 안 해주는" 상태가 만들어진다. libjvm 은 코드 캐시의 RW/RX 두 뷰가
///    있다고 믿고 동작하다가 엉뚱한 주소를 읽는다:
///
///      SIGSEGV at PcDescCache::add_pc_desc+0x68
///
///    맥('Designed for iPad')에서 실제로 그렇게 죽었다 — 거기서는 RX 를 직접 만들 수
///    있어서(mirrored=0) 미러가 필요 없는데 TXM 비트만 켜져 있었다.
__attribute__((visibility("default")))
BOOL DeviceHasTXM(void) {
    return FlameNativeHasJITFlags(FlameJITFlagForceMirrored | FlameJITFlagHasTXM);
}

/// StikDebug 에서 "Assign Script" 로 고를 수 있게 번들의 스크립트를 Documents 에 꺼내둔다.
/// (파일 앱에서 FlameLauncher 폴더를 열면 보인다 — Info.plist 의 UIFileSharingEnabled)
__attribute__((constructor))
static void flame_exportJITScript(void) {
    @autoreleasepool {
        NSString *src = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];
        if (!src) return;

        NSString *dst = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/UniversalJIT26.js"];
        NSFileManager *fm = NSFileManager.defaultManager;
        // 앱을 업데이트하면 스크립트도 바뀔 수 있다 — 내용이 다르면 덮어쓴다.
        if ([fm contentsEqualAtPath:src andPath:dst]) return;

        [fm removeItemAtPath:dst error:nil];
        NSError *err = nil;
        if ([fm copyItemAtPath:src toPath:dst error:&err]) {
            NSLog(@"[JIT26] JIT 스크립트를 Documents 에 꺼내뒀습니다: %@", dst);
        } else {
            NSLog(@"[JIT26] JIT 스크립트 복사 실패: %@", err.localizedDescription);
        }
    }
}
