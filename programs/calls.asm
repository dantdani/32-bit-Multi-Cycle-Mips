# jal / jr, nested calls with a stack, j, beq and bne in both directions.

        addi  $sp, $zero, 4000
        addi  $a0, $zero, 6
        jal   triangle              # $v0 = 6+5+4+3+2+1 = 21
        add   $s0, $v0, $zero
        beq   $s0, $zero, bad       # not taken
        addi  $t0, $zero, 21
        bne   $s0, $t0, bad         # not taken
        j     done
bad:
        addi  $s7, $zero, -1        # skipped when branches and jumps work
        j     done

triangle:                           # recursive n + triangle(n - 1)
        bne   $a0, $zero, recurse
        addi  $v0, $zero, 0
        jr    $ra
recurse:
        addi  $sp, $sp, -8
        sw    $ra, 4($sp)
        sw    $a0, 0($sp)
        addi  $a0, $a0, -1
        jal   triangle
        lw    $a0, 0($sp)
        lw    $ra, 4($sp)
        addi  $sp, $sp, 8
        add   $v0, $v0, $a0
        jr    $ra
done:
        nop
