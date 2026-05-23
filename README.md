# circom-stack

A Circom implementation of the immutable stack model from RareSkills' "Modeling the Stack Data Structure in ZK" article.

The circuit follows the article's core structure:

- `StackBuilder(n, bits)` accepts `n` fixed-width instructions.
- Each instruction is encoded as `[opcode, argument]` inside the flat `instr[2 * n]` input.
- Opcodes are `NOP = 0`, `PUSH = 1`, and `POP = 2`.
- `stack[row][column]` records the immutable stack snapshot after each instruction row.
- `sp[row]` is the stack pointer and points to the next unused stack cell.
- `CopyStack` and `ShouldCopy` compute which cells from the previous immutable row survive into the next row.

This version also constrains the stack pointer and rejects invalid state transitions:

- unknown opcodes are unsatisfiable;
- `POP` cannot be the first instruction;
- `POP` on an empty stack is unsatisfiable;
- every stack pointer is range-constrained and bounded by capacity.

## Install

```bash
npm install
```

The local machine also needs the Circom compiler. This repo was verified with `circom compiler 2.1.9`.

## Test

```bash
npm test
```

## Compile

```bash
npm run compile
```

The article-style example input is in [input/example.json](input/example.json).
