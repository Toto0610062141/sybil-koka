/* Shim Windows pour les appels POSIX utilises par sybilengine :
   - poll() : seul usage du moteur = stdin, evenement POLLIN.
   - read()  : seul usage du moteur = read(0, &b, 1) dans stdin-readbyte.
   Probleme (Windows/Wine) : aucun test non bloquant fiable sur un tuyau
   anonyme — PeekNamedPipe non supporte sous Wine (erreur 50) et bloquant
   apres vidange du tuyau ; WaitForSingleObject peut rester signale a tort
   alors que le tuyau est vide, et le read() CRT est bloquant : le moteur
   se garait alors dans read() en attente d'un octet de plus.
   Solution : un fil lecteur, bloque sur ReadFile, remplit un tampon ;
   poll() et read() ne consultent que ce tampon et ne bloquent jamais.
   Pour un fichier regulier en stdin, acces direct au CRT conserve. */
#include <windows.h>

struct pollfd { int fd; short events; short revents; };

extern int _read(int, void *, unsigned int); /* CRT msvcrt */

static HANDLE stdin_handle(void) { return GetStdHandle(STD_INPUT_HANDLE); }

static int stdin_is_disk(void) {
  HANDLE h = stdin_handle();
  return h != NULL && h != INVALID_HANDLE_VALUE && GetFileType(h) == FILE_TYPE_DISK;
}

/* --- tampon d'entree alimente par le fil lecteur --- */
#define KK_INBUF_SIZE 65536
static unsigned char inbuf[KK_INBUF_SIZE];
static volatile long in_head = 0;
static volatile long in_tail = 0;
static volatile int in_eof = 0;
static CRITICAL_SECTION in_cs;
static volatile int in_started = 0;

static DWORD WINAPI reader_thread(LPVOID arg) {
  HANDLE h = stdin_handle();
  unsigned char chunk[4096];
  (void)arg;
  for (;;) {
    DWORD got = 0;
    BOOL ok = ReadFile(h, chunk, sizeof(chunk), &got, NULL);
    if (!ok || got == 0) { in_eof = 1; return 0; }
    for (;;) {
      long used, i;
      EnterCriticalSection(&in_cs);
      used = in_tail - in_head;
      if (KK_INBUF_SIZE - used >= (long)got) {
        for (i = 0; i < (long)got; i++) inbuf[(in_tail + i) % KK_INBUF_SIZE] = chunk[i];
        in_tail += got;
        LeaveCriticalSection(&in_cs);
        break;
      }
      LeaveCriticalSection(&in_cs);
      Sleep(1);
    }
  }
}

static void ensure_reader(void) {
  if (in_started) return;
  InitializeCriticalSection(&in_cs);
  in_started = 1;
  CreateThread(NULL, 0, reader_thread, NULL, 0, NULL);
}

static int stdin_ready_buffered(void) {
  long avail;
  ensure_reader();
  EnterCriticalSection(&in_cs);
  avail = in_tail - in_head;
  LeaveCriticalSection(&in_cs);
  return avail > 0 || in_eof;
}

int poll(struct pollfd *fds, unsigned long nfds, int timeout) {
  DWORD deadline = (timeout > 0) ? GetTickCount() + (DWORD)timeout : 0;
  for (;;) {
    int ready = 0;
    unsigned long i;
    for (i = 0; i < nfds; i++) {
      fds[i].revents = 0;
      if (fds[i].fd == 0 && (fds[i].events & 1)) {
        int r = stdin_is_disk() ? 1 : stdin_ready_buffered();
        if (r) { fds[i].revents = (short)(fds[i].events & 1); ready++; }
      }
    }
    if (ready > 0 || timeout == 0) return ready;
    if (timeout > 0 && GetTickCount() >= deadline) return 0;
    Sleep(1);
  }
}

long read(int fd, void *buf, unsigned long count) {
  if (fd != 0 || stdin_is_disk()) {
    return (long)_read(fd, buf, (unsigned int)count);
  }
  ensure_reader();
  for (;;) {
    long avail, n, i;
    EnterCriticalSection(&in_cs);
    avail = in_tail - in_head;
    if (avail > 0) {
      n = (long)count < avail ? (long)count : avail;
      for (i = 0; i < n; i++) ((unsigned char *)buf)[i] = inbuf[(in_head + i) % KK_INBUF_SIZE];
      in_head += n;
      LeaveCriticalSection(&in_cs);
      return n;
    }
    LeaveCriticalSection(&in_cs);
    if (in_eof) return 0;
    Sleep(1); /* ne devrait pas arriver : le moteur ne lit que si poll > 0 */
  }
}
