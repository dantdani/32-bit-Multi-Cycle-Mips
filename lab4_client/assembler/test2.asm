# rtype_big.asm
# Stress-test for R-type instructions only
# No branches, no loads/stores, no immediates.
# Safe for your current Part B multicycle CPU.

        # -------------------------
        # Setup base values in $s0–$s7
        # -------------------------
        add   $s0, $zero, $zero       # s0 = 0
        nor   $s1, $zero, $zero       # s1 = 0xFFFFFFFF  (-1)
        sll   $s2, $s1, 1             # s2 = 0xFFFFFFFE  (-2)
        sub   $s3, $zero, $s1         # s3 = 1           (0 - (-1))
        add   $s4, $s3, $s3           # s4 = 2
        add   $s5, $s4, $s4           # s5 = 4
        add   $s6, $s5, $s4           # s6 = 6
        add   $s7, $s6, $s3           # s7 = 7

        # -------------------------
        # Basic arithmetic on $t0–$t6
        # -------------------------
        add   $t0, $s4, $s5           # t0 = 2 + 4  = 6
        sub   $t1, $t0, $s3           # t1 = 6 - 1  = 5
        and   $t2, $t0, $t1           # t2 = 6 & 5  = 4
        or    $t3, $t0, $t1           # t3 = 6 | 5  = 7
        xor   $t4, $t0, $t1           # t4 = 6 ^ 5  = 3
        nor   $t5, $t2, $t3           # t5 = ~(4 | 7) = ~(7) = 0xFFFFFFF8
        slt   $t6, $t4, $t1           # t6 = (3 < 5) ? 1 : 0 = 1
        slt   $t7, $t1, $t4           # t7 = (5 < 3) ? 1 : 0 = 0

        # -------------------------
        # Shift tests (sll/srl/sra)
        # -------------------------
        sll   $t8, $t6, 4             # t8 = 1 << 4 = 16
        srl   $t9, $t5, 2             # t9 = logical right shift of 0xFFFFFFF8 by 2
                                      #      = 0x3FFFFFFE
        sra   $t9, $t5, 2             # t9 = arithmetic right shift of 0xFFFFFFF8 by 2
                                      #      = 0xFFFFFFFE

        # -------------------------
        # More mixed logic/arith
        # -------------------------
        xor   $t0, $t8, $t6           # t0 = 16 ^ 1 = 17
        and   $t1, $t8, $t3           # t1 = 16 & 7 = 0
        or    $t2, $t9, $t6           # t2 = 0xFFFFFFFE | 1 = 0xFFFFFFFF
        sub   $t3, $t2, $t6           # t3 = 0xFFFFFFFF - 1 = 0xFFFFFFFE
        slt   $t4, $t1, $t0           # t4 = (0 < 17) ? 1 : 0 = 1
        slt   $t5, $t0, $t1           # t5 = (17 < 0) ? 1 : 0 = 0

        # -------------------------
        # A few more combinations
        # -------------------------
        and   $s0, $t2, $s1           # s0 = 0xFFFFFFFF & 0xFFFFFFFF = 0xFFFFFFFF
        or    $s1, $t3, $s0           # s1 = 0xFFFFFFFE | 0xFFFFFFFF = 0xFFFFFFFF
        xor   $s2, $t3, $s0           # s2 = 0xFFFFFFFE ^ 0xFFFFFFFF = 1
        sub   $s3, $s2, $s3           # s3 = 1 - 1 = 0
        slt   $s4, $s3, $s2           # s4 = (0 < 1) ? 1 : 0 = 1
        slt   $s5, $s2, $s3           # s5 = (1 < 0) ? 1 : 0 = 0

        # -------------------------
        # Some NOPs at the end (real nop supported by assembler)
        # -------------------------
        nop
        nop
        nop
        nop
