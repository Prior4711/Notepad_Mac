#include <stdio.h>

int add(int a, int b) {
    int sum = a + b;
    return sum;
}

int main(void) {
    int x = 2;
    int y = 3;
    int z = add(x, y);
    printf("z=%d\n", z);
    return 0;
}
