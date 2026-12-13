CXX = clang++
CXXFLAGS ?= -std=c++23 -O3 -mcpu=native -DNDEBUG -Wall -Wextra
INCLUDES := -Iglaze/include
TARGET := build/glaze-bench
SRC := src/main.cpp
FIXTURES ?= ../fixtures

.PHONY: all run memory clean

all: $(TARGET)

$(TARGET): $(SRC)
	@mkdir -p $(dir $(TARGET))
	$(CXX) $(CXXFLAGS) $(INCLUDES) $< -o $@

run: $(TARGET)
	./$(TARGET) $(FIXTURES)

memory: $(TARGET)
	./$(TARGET) --memory $(FIXTURES)

clean:
	rm -rf build
