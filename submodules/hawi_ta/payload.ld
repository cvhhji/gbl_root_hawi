ENTRY(hawi_entry)
SECTIONS {
  . = 0;
  .payload : { KEEP(*(.text.entry)) *(.text*) *(.rodata*) *(.data*) }
  /DISCARD/ : { *(.comment*) *(.eh_frame*) *(.ARM.attributes*) }
}
