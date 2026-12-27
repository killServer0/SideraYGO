#include <cerrno>
#include <cstddef>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fcntl.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/landlock.h>
#include <linux/seccomp.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/socket.h>
#include <unistd.h>

namespace {
namespace fs = std::filesystem;
constexpr auto fileRead = LANDLOCK_ACCESS_FS_READ_FILE;
constexpr auto dirRead = fileRead | LANDLOCK_ACCESS_FS_READ_DIR;
constexpr auto run = LANDLOCK_ACCESS_FS_EXECUTE;
constexpr auto writeFile = LANDLOCK_ACCESS_FS_WRITE_FILE | LANDLOCK_ACCESS_FS_TRUNCATE;
constexpr auto work = dirRead | writeFile | LANDLOCK_ACCESS_FS_MAKE_REG | LANDLOCK_ACCESS_FS_MAKE_DIR
                    | LANDLOCK_ACCESS_FS_REMOVE_FILE | LANDLOCK_ACCESS_FS_REMOVE_DIR | LANDLOCK_ACCESS_FS_REFER;

void require(bool ok) {
    if (!ok) {
        std::perror("isolation");
        std::exit(70);
    }
}

void allow(int ruleset, const fs::path &path, __u64 rights) {
    const int fd = open(path.c_str(), O_PATH | O_CLOEXEC);
    require(fd >= 0);
    landlock_path_beneath_attr rule{};
    rule.parent_fd = fd;
    rule.allowed_access = rights;
    require(syscall(SYS_landlock_add_rule, ruleset, LANDLOCK_RULE_PATH_BENEATH, &rule, 0) == 0);
    close(fd);
}

void restrictFiles(const fs::path &root) {
    // 需要 Landlock ABI 3 及以上，无法隔离时直接退出。只有本次临时目录可新建文件。
    landlock_ruleset_attr attr{};
    attr.handled_access_fs = (LANDLOCK_ACCESS_FS_TRUNCATE << 1) - 1;
    const int rules = syscall(SYS_landlock_create_ruleset, &attr, sizeof(attr), 0);
    require(rules >= 0);
    for (const auto &dir : {"/usr/lib", "/usr/share/fonts", "/usr/share/fontconfig", "/etc/fonts",
                            "/var/cache/fontconfig", "/usr/share/locale", "/usr/share/zoneinfo"})
        allow(rules, dir, dirRead);
    for (const auto &file : {"/etc/ld.so.cache", "/dev/urandom"}) allow(rules, file, fileRead);
    allow(rules, "/dev/null", fileRead | LANDLOCK_ACCESS_FS_WRITE_FILE);
    allow(rules, "/lib64/ld-linux-x86-64.so.2", fileRead | run);
    allow(rules, "/usr/bin/ffmpeg", fileRead | run);
    allow(rules, root / "bin/render", fileRead | run);
    allow(rules, root / "bin/SideraEngine.exe", fileRead | run);
    allow(rules, root / "resources", dirRead);
    allow(rules, root / "qt", dirRead);
    allow(rules, ".", work);
    require(syscall(SYS_landlock_restrict_self, rules, 0) == 0);
    close(rules);
}

#define BLOCK(n) BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_##n, 0, 1), \
                 BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM)

void restrictSystemCalls() {
    // 不允许新建或连接网络及本机服务。保留 Qt 子进程用的匿名管道。
    sock_filter code[] = {
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(seccomp_data, arch)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_X86_64, 1, 0),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(seccomp_data, nr)),
        BPF_JUMP(BPF_JMP | BPF_JGE | BPF_K, 0x40000000, 0, 1),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
        BLOCK(socket), BLOCK(connect), BLOCK(io_uring_setup), BLOCK(ptrace), BLOCK(process_vm_readv),
        BLOCK(process_vm_writev), BLOCK(pidfd_getfd), BLOCK(mount), BLOCK(unshare), BLOCK(setns),
        BLOCK(chmod), BLOCK(fchmod), BLOCK(fchmodat), BLOCK(chown), BLOCK(fchown), BLOCK(fchownat),
        BLOCK(bpf), BLOCK(perf_event_open), BLOCK(keyctl), BLOCK(add_key), BLOCK(request_key),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW)
    };
    sock_fprog program{static_cast<unsigned short>(sizeof(code) / sizeof(*code)), code};
    require(prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &program) == 0);
}
}

int main() {
    const auto root = fs::canonical("/proc/self/exe").parent_path().parent_path();
    require(prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) == 0);
    restrictFiles(root);
    restrictSystemCalls();
    // 内核或策略不符时拒绝处理录像。不读取探测文件，也不会向外发送数据。
    require(socket(AF_INET, SOCK_STREAM, 0) == -1 && errno == EPERM);
    require(open("/etc/hosts", O_RDONLY | O_CLOEXEC) == -1 && errno == EACCES);
    execl((root / "bin/render").c_str(), "render", nullptr);
    return 70;
}
