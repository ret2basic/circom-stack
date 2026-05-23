pragma circom 2.1.9;

include "circomlib/circuits/bitify.circom";
include "circomlib/circuits/comparators.circom";
include "circomlib/circuits/gates.circom";

template AND3() {
    signal input in[3];
    signal output out;

    signal partial;
    partial <== in[0] * in[1];
    out <== partial * in[2];
}

template ShouldCopy(column, bits) {
    signal input sp;
    signal input is_pop;
    signal input is_push;
    signal input is_nop;
    signal output out;

    is_pop + is_push + is_nop === 1;
    is_pop * (1 - is_pop) === 0;
    is_push * (1 - is_push) === 0;
    is_nop * (1 - is_nop) === 0;

    signal sp_is_zero;
    signal sp_gte_one;
    sp_is_zero <== IsZero()(sp);
    sp_gte_one <== 1 - sp_is_zero;

    signal sp_is_one;
    signal sp_gte_two;
    sp_is_one <== IsEqual()([sp, 1]);
    sp_gte_two <== (1 - sp_is_zero) * (1 - sp_is_one);

    is_pop * sp_is_zero === 0;

    signal one_below_sp;
    signal two_below_sp;
    one_below_sp <== LessEqThan(bits)([column, sp - 1]);
    two_below_sp <== LessEqThan(bits)([column, sp - 2]);

    component keep_on_push_or_nop = AND3();
    keep_on_push_or_nop.in[0] <== sp_gte_one;
    keep_on_push_or_nop.in[1] <== one_below_sp;
    keep_on_push_or_nop.in[2] <== is_push + is_nop;

    component keep_on_pop = AND3();
    keep_on_pop.in[0] <== sp_gte_two;
    keep_on_pop.in[1] <== two_below_sp;
    keep_on_pop.in[2] <== is_pop;

    out <== keep_on_push_or_nop.out + keep_on_pop.out;
}

template CopyStack(max_height, bits) {
    signal input sp;
    signal input is_pop;
    signal input is_push;
    signal input is_nop;
    signal output out[max_height];

    component should_copy[max_height];
    for (var column = 0; column < max_height; column++) {
        should_copy[column] = ShouldCopy(column, bits);
        should_copy[column].sp <== sp;
        should_copy[column].is_pop <== is_pop;
        should_copy[column].is_push <== is_push;
        should_copy[column].is_nop <== is_nop;
        out[column] <== should_copy[column].out;
    }
}

template StackBuilder(n, bits) {
    assert(n > 0);
    assert(n < 2 ** bits);

    var NOP = 0;
    var PUSH = 1;
    var POP = 2;

    var IS_NOP = 0;
    var IS_PUSH = 1;
    var IS_POP = 2;
    var ARG = 3;

    var SAME = 0;
    var INC = 1;
    var DEC = 2;

    signal input instr[2 * n];
    signal output sp[n + 1];
    signal output stack[n][n];

    signal meta_table[n][4];
    signal sp_branch[n][3];

    (instr[0] - PUSH) * (instr[0] - NOP) === 0;

    signal first_op_is_push;
    first_op_is_push <== IsEqual()([instr[0], PUSH]);

    sp[0] <== 0;
    sp[1] <== first_op_is_push;

    stack[0][0] <== first_op_is_push * instr[1];
    for (var column = 1; column < n; column++) {
        stack[0][column] <== 0;
    }

    meta_table[0][IS_NOP] <== 1 - first_op_is_push;
    meta_table[0][IS_PUSH] <== first_op_is_push;
    meta_table[0][IS_POP] <== 0;
    meta_table[0][ARG] <== instr[1];

    sp_branch[0][SAME] <== 0;
    sp_branch[0][INC] <== first_op_is_push;
    sp_branch[0][DEC] <== 0;

    component eq_push[n];
    component eq_nop[n];
    component eq_pop[n];
    component copy_stack[n];
    component eq_sp[n][n];

    signal eq_sp_and_is_push[n][n];
    signal previous_cell_if_should_copy[n][n];

    for (var column = 0; column < n; column++) {
        eq_sp_and_is_push[0][column] <== 0;
        previous_cell_if_should_copy[0][column] <== 0;
    }

    for (var row = 1; row < n; row++) {
        eq_push[row] = IsEqual();
        eq_push[row].in[0] <== instr[2 * row];
        eq_push[row].in[1] <== PUSH;
        meta_table[row][IS_PUSH] <== eq_push[row].out;

        eq_nop[row] = IsEqual();
        eq_nop[row].in[0] <== instr[2 * row];
        eq_nop[row].in[1] <== NOP;
        meta_table[row][IS_NOP] <== eq_nop[row].out;

        eq_pop[row] = IsEqual();
        eq_pop[row].in[0] <== instr[2 * row];
        eq_pop[row].in[1] <== POP;
        meta_table[row][IS_POP] <== eq_pop[row].out;

        meta_table[row][ARG] <== instr[2 * row + 1];

        copy_stack[row] = CopyStack(n, bits);
        copy_stack[row].sp <== sp[row];
        copy_stack[row].is_push <== meta_table[row][IS_PUSH];
        copy_stack[row].is_nop <== meta_table[row][IS_NOP];
        copy_stack[row].is_pop <== meta_table[row][IS_POP];

        for (var column = 0; column < n; column++) {
            previous_cell_if_should_copy[row][column] <== copy_stack[row].out[column] * stack[row - 1][column];

            eq_sp[row][column] = IsEqual();
            eq_sp[row][column].in[0] <== column;
            eq_sp[row][column].in[1] <== sp[row];
            eq_sp_and_is_push[row][column] <== eq_sp[row][column].out * meta_table[row][IS_PUSH];

            stack[row][column] <== eq_sp_and_is_push[row][column] * meta_table[row][ARG] + previous_cell_if_should_copy[row][column];
        }

        sp_branch[row][INC] <== meta_table[row][IS_PUSH] * (sp[row] + 1);
        sp_branch[row][SAME] <== meta_table[row][IS_NOP] * sp[row];
        sp_branch[row][DEC] <== meta_table[row][IS_POP] * (sp[row] - 1);
        sp[row + 1] <== sp_branch[row][INC] + sp_branch[row][SAME] + sp_branch[row][DEC];
    }

    component sp_bits[n + 1];
    component sp_lte_capacity[n + 1];
    for (var row = 0; row <= n; row++) {
        sp_bits[row] = Num2Bits(bits);
        sp_bits[row].in <== sp[row];

        sp_lte_capacity[row] = LessEqThan(bits);
        sp_lte_capacity[row].in[0] <== sp[row];
        sp_lte_capacity[row].in[1] <== n;
        sp_lte_capacity[row].out === 1;
    }
}

component main = StackBuilder(3, 4);
