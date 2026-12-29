// Kommentar mit Umlauten: ä ö ü ß
#include <string>
static const int answer = 42;
int compute(int x) {
    // string test
    std::string s = "hello \"world\"";
    if (x > 0 && x < 100) {
        return x + answer; /* block comment */
    }
    return -1;
}


