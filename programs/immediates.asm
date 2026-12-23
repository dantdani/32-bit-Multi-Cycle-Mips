# addi and slti sign-extend; andi, ori and xori zero-extend.

        addi  $s0, $zero, -1        # 0xFFFFFFFF
        andi  $t0, $s0, 0xF0F0      # 0x0000F0F0
        ori   $t1, $zero, 0x8000    # 0x00008000
        xori  $t2, $s0, 0xFFFF      # 0xFFFF0000
        slti  $t3, $s0, 0           # 1  (-1 < 0, signed)
        slti  $t4, $zero, -5        # 0
        sll   $t5, $t1, 16          # 0x80000000
        sra   $t6, $t5, 31          # 0xFFFFFFFF
        srl   $t7, $t5, 31          # 0x00000001
        slt   $s1, $t5, $zero       # 1  (most negative < 0)
        nop
