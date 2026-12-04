// vkbd: a virtual keyboard and mouse for driving the game on a machine with no one at it.
// Reads commands from stdin (feed it a fifo), one per line:
//   d KEY        key down          u KEY        key up          t KEY [ms]  tap (default 60 ms)
//   m DX DY      relative mouse, split into small steps          b L|R down/up: bd L, bu L
//   w N          wheel notches     s MS         sleep           q           quit
// KEY: A-Z, 0-9, SPACE, ENTER, ESC, TAB, LSHIFT, LCTRL, LALT, UP, DOWN, LEFT, RIGHT, F1-F12, BACKSPACE, GRAVE
#include <fcntl.h>
#include <linux/input-event-codes.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int fd;

static void emit(int type, int code, int val) {
  struct input_event e;
  memset(&e, 0, sizeof e);
  e.type = type; e.code = code; e.value = val;
  if (write(fd, &e, sizeof e) < 0) perror("write");
}
static void syn(void) { emit(EV_SYN, SYN_REPORT, 0); }

static int keycode(const char *k) {
  if (strlen(k) == 1) {
    static const int letters[26] = {KEY_A,KEY_B,KEY_C,KEY_D,KEY_E,KEY_F,KEY_G,KEY_H,KEY_I,KEY_J,KEY_K,KEY_L,KEY_M,
      KEY_N,KEY_O,KEY_P,KEY_Q,KEY_R,KEY_S,KEY_T,KEY_U,KEY_V,KEY_W,KEY_X,KEY_Y,KEY_Z};
    static const int digits[10] = {KEY_0,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9};
    if (k[0] >= 'A' && k[0] <= 'Z') return letters[k[0]-'A'];
    if (k[0] >= '0' && k[0] <= '9') return digits[k[0]-'0'];
  }
  struct { const char *n; int c; } t[] = {
    {"SPACE",KEY_SPACE},{"ENTER",KEY_ENTER},{"ESC",KEY_ESC},{"TAB",KEY_TAB},{"LSHIFT",KEY_LEFTSHIFT},
    {"LCTRL",KEY_LEFTCTRL},{"LALT",KEY_LEFTALT},{"UP",KEY_UP},{"DOWN",KEY_DOWN},{"LEFT",KEY_LEFT},{"RIGHT",KEY_RIGHT},
    {"BACKSPACE",KEY_BACKSPACE},{"GRAVE",KEY_GRAVE},{"F1",KEY_F1},{"F2",KEY_F2},{"F3",KEY_F3},{"F4",KEY_F4},
    {"F5",KEY_F5},{"F6",KEY_F6},{"F7",KEY_F7},{"F8",KEY_F8},{"F9",KEY_F9},{"F10",KEY_F10},{"F11",KEY_F11},{"F12",KEY_F12},
    {"CAPS",KEY_CAPSLOCK},{"MINUS",KEY_MINUS},{"EQUAL",KEY_EQUAL},{"SLASH",KEY_SLASH},{"DOT",KEY_DOT},{"COMMA",KEY_COMMA},
  };
  for (unsigned i = 0; i < sizeof t / sizeof t[0]; i++) if (!strcmp(k, t[i].n)) return t[i].c;
  return -1;
}

static void key(int code, int down) { emit(EV_KEY, code, down); syn(); }
static void msleep(int ms) { usleep((useconds_t)ms * 1000); }

int main(void) {
  fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
  if (fd < 0) { perror("open /dev/uinput"); return 1; }
  ioctl(fd, UI_SET_EVBIT, EV_KEY);
  for (int c = 1; c < 256; c++) ioctl(fd, UI_SET_KEYBIT, c);
  ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
  ioctl(fd, UI_SET_KEYBIT, BTN_RIGHT);
  ioctl(fd, UI_SET_KEYBIT, BTN_MIDDLE);
  ioctl(fd, UI_SET_EVBIT, EV_REL);
  ioctl(fd, UI_SET_RELBIT, REL_X);
  ioctl(fd, UI_SET_RELBIT, REL_Y);
  ioctl(fd, UI_SET_RELBIT, REL_WHEEL);
  struct uinput_setup us;
  memset(&us, 0, sizeof us);
  us.id.bustype = BUS_USB; us.id.vendor = 0x1209; us.id.product = 0xc0de;
  strcpy(us.name, "cyberfall-harness virtual input");
  ioctl(fd, UI_DEV_SETUP, &us);
  ioctl(fd, UI_DEV_CREATE);
  sleep(1);
  fprintf(stderr, "vkbd ready\n");
  char line[256];
  while (fgets(line, sizeof line, stdin)) {
    char op[8] = {0}, a[32] = {0};
    int x = 0, y = 0;
    int n = sscanf(line, "%7s %31s %d %d", op, a, &x, &y);
    if (n < 1) continue;
    if (!strcmp(op, "q")) break;
    if (!strcmp(op, "s") && n >= 2) { msleep(atoi(a)); continue; }
    if (!strcmp(op, "m") && n >= 3) {
      int dx = atoi(a), dy = x, steps = abs(dx) > abs(dy) ? abs(dx) : abs(dy);
      steps = steps / 8 + 1;
      for (int i = 1; i <= steps; i++) {
        emit(EV_REL, REL_X, dx * i / steps - dx * (i - 1) / steps);
        emit(EV_REL, REL_Y, dy * i / steps - dy * (i - 1) / steps);
        syn();
        msleep(4);
      }
      continue;
    }
    if (!strcmp(op, "w") && n >= 2) { emit(EV_REL, REL_WHEEL, atoi(a)); syn(); continue; }
    if ((!strcmp(op, "bd") || !strcmp(op, "bu")) && n >= 2) {
      key(a[0] == 'R' ? BTN_RIGHT : BTN_LEFT, op[1] == 'd');
      continue;
    }
    int code = keycode(a);
    if (code < 0) { fprintf(stderr, "unknown key %s\n", a); continue; }
    if (!strcmp(op, "d")) key(code, 1);
    else if (!strcmp(op, "u")) key(code, 0);
    else if (!strcmp(op, "t")) { key(code, 1); msleep(n >= 3 && x > 0 ? x : 60); key(code, 0); }
  }
  ioctl(fd, UI_DEV_DESTROY);
  close(fd);
  return 0;
}
