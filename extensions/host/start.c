// Where an extension starts, as a Blood library can't have a function called `main`.
#include <string.h>
#include <unistd.h>

int goblin_extension(int count, char **args);
int blood_last_trap_code(void);
const char *blood_last_trap_msg(void);

int main(int count, char **args) {
    if (goblin_extension(count, args)) return 0;
    if (!blood_last_trap_code()) return 1;
    // The Blood crashed. 3 tells goblin that what's on stderr is why.
    const char *why = blood_last_trap_msg();
    if (!why || !*why) why = "it crashed";
    if (write(2, why, strlen(why)) < 0) return 1;
    return 3;
}
