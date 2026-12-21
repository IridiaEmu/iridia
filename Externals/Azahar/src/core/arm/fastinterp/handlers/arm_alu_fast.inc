// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

// Operand-specialized forms of the ARM ALU ops (see SpecializeOperands).

#define ALU_IMM() (inst->dp.imm)
#define ALU_REG() (state_.regs[inst->dp.rm])

handle_AndImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] & op2;
    DISPATCH();
}

handle_AndReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] & op2;
    DISPATCH();
}

handle_EorImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] ^ op2;
    DISPATCH();
}

handle_EorReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] ^ op2;
    DISPATCH();
}

handle_SubImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] - op2;
    DISPATCH();
}

handle_SubReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] - op2;
    DISPATCH();
}

handle_RsbImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = op2 - state_.regs[inst->dp.rn];
    DISPATCH();
}

handle_RsbReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = op2 - state_.regs[inst->dp.rn];
    DISPATCH();
}

handle_AddImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] + op2;
    DISPATCH();
}

handle_AddReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] + op2;
    DISPATCH();
}

handle_AdcImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] + op2 + (state_.lazy_flags.GetC() ? 1u : 0u);
    DISPATCH();
}

handle_AdcReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] + op2 + (state_.lazy_flags.GetC() ? 1u : 0u);
    DISPATCH();
}

handle_SbcImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] - op2 - (1 - (state_.lazy_flags.GetC() ? 1u : 0u));
    DISPATCH();
}

handle_SbcReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] - op2 - (1 - (state_.lazy_flags.GetC() ? 1u : 0u));
    DISPATCH();
}

handle_RscImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = op2 - state_.regs[inst->dp.rn] - (1 - (state_.lazy_flags.GetC() ? 1u : 0u));
    DISPATCH();
}

handle_RscReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = op2 - state_.regs[inst->dp.rn] - (1 - (state_.lazy_flags.GetC() ? 1u : 0u));
    DISPATCH();
}

handle_OrrImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] | op2;
    DISPATCH();
}

handle_OrrReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] | op2;
    DISPATCH();
}

handle_MovImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = op2;
    DISPATCH();
}

handle_MovReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = op2;
    DISPATCH();
}

handle_BicImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] & ~op2;
    DISPATCH();
}

handle_BicReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = state_.regs[inst->dp.rn] & ~op2;
    DISPATCH();
}

handle_MvnImm: {
    const u32 op2 = ALU_IMM();
    state_.regs[inst->rd] = ~op2;
    DISPATCH();
}

handle_MvnReg: {
    const u32 op2 = ALU_REG();
    state_.regs[inst->rd] = ~op2;
    DISPATCH();
}

handle_CmpImm: {
    const u32 op1 = state_.regs[inst->dp.rn];
    const u32 op2 = ALU_IMM();
#ifdef __aarch64__
    u32 nzcv;
    ARM64_CMP(op1, op2, nzcv);
    state_.lazy_flags.SetPacked(nzcv);
#else
    state_.lazy_flags.op = FlagOp::Cmp;
    state_.lazy_flags.result = op1 - op2;
    state_.lazy_flags.operand1 = op1;
    state_.lazy_flags.operand2 = op2;
#endif
    DISPATCH();
}

handle_CmpReg: {
    const u32 op1 = state_.regs[inst->dp.rn];
    const u32 op2 = ALU_REG();
#ifdef __aarch64__
    u32 nzcv;
    ARM64_CMP(op1, op2, nzcv);
    state_.lazy_flags.SetPacked(nzcv);
#else
    state_.lazy_flags.op = FlagOp::Cmp;
    state_.lazy_flags.result = op1 - op2;
    state_.lazy_flags.operand1 = op1;
    state_.lazy_flags.operand2 = op2;
#endif
    DISPATCH();
}

handle_CmnImm: {
    const u32 op1 = state_.regs[inst->dp.rn];
    const u32 op2 = ALU_IMM();
#ifdef __aarch64__
    u32 nzcv;
    ARM64_CMN(op1, op2, nzcv);
    state_.lazy_flags.SetPacked(nzcv);
#else
    state_.lazy_flags.op = FlagOp::Cmn;
    state_.lazy_flags.result = op1 + op2;
    state_.lazy_flags.operand1 = op1;
    state_.lazy_flags.operand2 = op2;
#endif
    DISPATCH();
}

handle_CmnReg: {
    const u32 op1 = state_.regs[inst->dp.rn];
    const u32 op2 = ALU_REG();
#ifdef __aarch64__
    u32 nzcv;
    ARM64_CMN(op1, op2, nzcv);
    state_.lazy_flags.SetPacked(nzcv);
#else
    state_.lazy_flags.op = FlagOp::Cmn;
    state_.lazy_flags.result = op1 + op2;
    state_.lazy_flags.operand1 = op1;
    state_.lazy_flags.operand2 = op2;
#endif
    DISPATCH();
}

#undef ALU_IMM
#undef ALU_REG
