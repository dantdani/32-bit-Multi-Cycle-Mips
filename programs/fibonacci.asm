# Stores the first 16 Fibonacci numbers in data memory, then reads them back
# and leaves their sum (1596) in $v0.

        addi  $s0, $zero, 0         # write pointer
        addi  $t0, $zero, 0         # F(n)
        addi  $t1, $zero, 1         # F(n+1)
        addi  $t2, $zero, 16        # count
fill:
        sw    $t0, 0($s0)
        add   $t3, $t0, $t1
        add   $t0, $t1, $zero
        add   $t1, $t3, $zero
        addi  $s0, $s0, 4
        addi  $t2, $t2, -1
        bne   $t2, $zero, fill

        addi  $v0, $zero, 0
        addi  $s1, $zero, 0         # read pointer
sum:
        lw    $t4, 0($s1)
        add   $v0, $v0, $t4
        addi  $s1, $s1, 4
        bne   $s1, $s0, sum
        nop
