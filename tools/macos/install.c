// Publish a verified bundle in one filesystem operation. A successful swap
// leaves the previous bundle in the temporary directory for cleanup.
#include <stdio.h>

int main(int argc, char **argv) {
    if (argc != 3 && argc != 4) return 2;
    if (renamex_np(argv[1], argv[2], argc == 4 ? RENAME_SWAP : RENAME_EXCL)) {
        perror("Cannot install SmashHits");
        return 1;
    }
    return 0;
}
