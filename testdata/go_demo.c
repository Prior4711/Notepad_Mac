#include <stdio.h>

int add(int a, int b) {
    int sum = a + b;
    return sum;
}

int mul(int a, int b) {
    return add(a * b, b);
}

int main(void) {
    int x = 3;
    int y = 4;
    int z = add(x, y);
    int w = mul(z, y);
    printf("%d %d\n", z, w);
    return 0;
}
