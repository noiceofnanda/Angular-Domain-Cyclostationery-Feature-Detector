## ================================================================
## Zybo_Z7_fixed.xdc  -  Timing-corrected constraints (FIXED)
##
## KEY CHANGE: LED pin assignments corrected to match actual function:
##   LED0 (M14) = detection_result  (ON = OFDM detected)
##   LED1 (M15) = detection_done    (ON = evaluation complete)
##   LED2 (G14) = heartbeat         (~1 Hz blink - confirms clock OK)
##   LED3 (D18) = feed_done_led     (ON = all ROM samples sent)
##
## Previous XDC had detection_done/detection_result SWAPPED on LEDs.
## ================================================================

## ---- System clock: 125 MHz ------------------------------------
set_property -dict { PACKAGE_PIN K17  IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -add -name sys_clk_pin -period 8.000 -waveform {0 4} [get_ports { clk }]

## ---- Async reset path (CDC - not timed) -----------------------
set_false_path -to [get_pins {u_dut/rst_sync_d1_reg/D u_dut/rst_sync_d2_reg/D}]

## ---- Slow board inputs (not timed - change at human speed) ----
set_false_path -from [get_ports { rst en sel }]

## ---- Output ports: LEDs (not timed) ---------------------------
set_false_path -to [get_ports { detection_result detection_done heartbeat feed_done_led }]

## ---- BTN0 → rst  (active HIGH: press to reset) ----------------
set_property -dict { PACKAGE_PIN K18  IOSTANDARD LVCMOS33 } [get_ports { rst }]

## ---- Switches --------------------------------------------------
## SW0 → en   (slide ON to start detection)
set_property -dict { PACKAGE_PIN G15  IOSTANDARD LVCMOS33 } [get_ports { en }]
## SW1 → sel  (unused in current design, reserved)
set_property -dict { PACKAGE_PIN P15  IOSTANDARD LVCMOS33 } [get_ports { sel }]

## ---- LEDs (CORRECTED assignments) -----------------------------
## LED0 → detection_result  (ON = OFDM frame detected)
set_property -dict { PACKAGE_PIN M14  IOSTANDARD LVCMOS33 } [get_ports { detection_result }]
## LED1 → detection_done    (ON = evaluation complete)
set_property -dict { PACKAGE_PIN M15  IOSTANDARD LVCMOS33 } [get_ports { detection_done }]
## LED2 → heartbeat         (~1 Hz blink - confirms FPGA running)
set_property -dict { PACKAGE_PIN G14  IOSTANDARD LVCMOS33 } [get_ports { heartbeat }]
## LED3 → feed_done_led     (ON = all ROM samples have been sent)
set_property -dict { PACKAGE_PIN D18  IOSTANDARD LVCMOS33 } [get_ports { feed_done_led }]

## ---- Bitstream settings ---------------------------------------
set_property BITSTREAM.GENERAL.COMPRESS TRUE  [current_design]
set_property CONFIG_VOLTAGE 3.3               [current_design]
set_property CFGBVS VCCO                      [current_design]
