const assert = require("assert");
const path = require("path");
const { before, describe, it } = require("node:test");
const wasmTester = require("circom_tester").wasm;

const NOP = 0;
const PUSH = 1;
const POP = 2;

async function expectRejected(circuit, input) {
  await assert.rejects(async () => {
    const witness = await circuit.calculateWitness(input, true);
    await circuit.checkConstraints(witness);
  });
}

function simulateStack(instr, steps) {
  const sp = [0];
  const stack = [];
  let pointer = 0;
  let previous = Array(steps).fill(0);

  for (let row = 0; row < steps; row++) {
    const opcode = instr[2 * row];
    const argument = instr[2 * row + 1];
    const current = Array(steps).fill(0);

    if (row === 0 && opcode === POP) {
      return null;
    }

    if (opcode === PUSH) {
      if (pointer >= steps) {
        return null;
      }

      for (let column = 0; column < pointer; column++) {
        current[column] = previous[column];
      }
      current[pointer] = argument;
      pointer += 1;
    } else if (opcode === NOP) {
      for (let column = 0; column < pointer; column++) {
        current[column] = previous[column];
      }
    } else if (opcode === POP) {
      if (pointer === 0) {
        return null;
      }

      for (let column = 0; column < pointer - 1; column++) {
        current[column] = previous[column];
      }
      pointer -= 1;
    } else {
      return null;
    }

    stack.push(current);
    sp.push(pointer);
    previous = current;
  }

  return { sp, stack };
}

describe("StackBuilder", function () {
  let circuit;

  before(async function () {
    circuit = await wasmTester(path.join(__dirname, "../circuits/stack.circom"), {
      include: [path.join(__dirname, "../node_modules")],
    });
  });

  it("handles the article's three PUSH example", async function () {
    const witness = await circuit.calculateWitness({ instr: [PUSH, 16, PUSH, 20, PUSH, 22] }, true);
    await circuit.checkConstraints(witness);

    await circuit.assertOut(witness, {
      sp: [0, 1, 2, 3],
      stack: [
        [16, 0, 0],
        [16, 20, 0],
        [16, 20, 22],
      ],
    });
  });

  it("copies the active stack on NOP", async function () {
    const witness = await circuit.calculateWitness({ instr: [PUSH, 10, NOP, 999, PUSH, 11] }, true);
    await circuit.checkConstraints(witness);

    await circuit.assertOut(witness, {
      sp: [0, 1, 1, 2],
      stack: [
        [10, 0, 0],
        [10, 0, 0],
        [10, 11, 0],
      ],
    });
  });

  it("removes the top stack element on POP", async function () {
    const witness = await circuit.calculateWitness({ instr: [PUSH, 10, PUSH, 20, POP, 0] }, true);
    await circuit.checkConstraints(witness);

    await circuit.assertOut(witness, {
      sp: [0, 1, 2, 1],
      stack: [
        [10, 0, 0],
        [10, 20, 0],
        [10, 0, 0],
      ],
    });
  });

  it("rejects POP as the first instruction", async function () {
    await expectRejected(circuit, { instr: [POP, 0, NOP, 0, NOP, 0] });
  });

  it("rejects POP on an empty stack", async function () {
    await expectRejected(circuit, { instr: [NOP, 0, POP, 0, NOP, 0] });
  });

  it("rejects unknown opcodes", async function () {
    await expectRejected(circuit, { instr: [PUSH, 1, 7, 0, NOP, 0] });
  });

  it("matches the reference model for every three-step opcode sequence", async function () {
    const opcodes = [NOP, PUSH, POP];

    for (const first of opcodes) {
      for (const second of opcodes) {
        for (const third of opcodes) {
          const instr = [first, 10, second, 20, third, 30];
          const expected = simulateStack(instr, 3);

          if (expected === null) {
            await expectRejected(circuit, { instr });
            continue;
          }

          const witness = await circuit.calculateWitness({ instr }, true);
          await circuit.checkConstraints(witness);
          await circuit.assertOut(witness, expected);
        }
      }
    }
  });
});
