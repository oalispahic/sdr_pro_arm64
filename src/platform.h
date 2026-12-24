// Key presses, as the interface takes them. The Mac's side of it is in mac/.
#pragma once
#include <string>
#include <vector>

enum class Key { None, Up, Down, Left, Right, Enter, Esc, Backspace, Tab, Char };
struct KeyPress {
    Key key{Key::None};
    char ch{0};       // for Char, and the plain letter when an arrow came from F X Z C without fn
    bool repeat{false};
    bool release{false};  // the key was let go
    long held{0};         // milliseconds it has been down
};

long millis();
