// Copyright 2026 Citra Emulator Project / Azahar Emulator Project
// Licensed under GPLv2 or any later version
// Refer to the misc/licenses/gplv2.txt file included.

// Special handlers: Invalid, Nop, EndBlock, PcSetup

handle_Invalid:
    // Invalid instruction - stop execution without counting it
    executed += inst->ticks_before;
    SET_PC(GET_PC());
    goto finish;

handle_Nop:
    DISPATCH();

handle_EndBlock:
    // Synthetic block terminator (zero ticks): chain straight to the next block
    // instead of returning to Run().
    SET_PC(GET_PC());
    goto chain;

handle_CondCheck:
    // Guards the next slot, a conditional instruction whose handler doesn't check.
    // Zero ticks and size; a skipped instruction's ticks still count via the offsets.
    if (!CheckCondition(inst->cond)) {
        ++inst;
    }
    DISPATCH();

handle_PcSetup:
    // Materialize the precomputed PC into regs[15] for the next instruction, which
    // reads R15 as a source and couldn't be folded at decode. Zero ticks; no PC advance.
    state_.regs[15] = inst->imm32;
    DISPATCH();
