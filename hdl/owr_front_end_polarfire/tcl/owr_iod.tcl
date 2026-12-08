# ---------------------------------------------------------------------------------------------------
# Copyright (c) 2026 by Julian Schneider
# Authors: Julian Schneider
# ---------------------------------------------------------------------------------------------------
#
# Creates the Libero SoC components of owr_front_end_polarfire in the open Libero project:
#   OWR_PF_TX_CCC  transmit clock conditioning circuit with clock training (PF_IOD_TX_CCC):
#                  LinkClk (global) and the high-speed I/O clock from the reference clock
#   OWR_PF_TX      IOD generic transmit interface TX_DDRX_B (PF_IOD_GENERIC_TX): ratio 4, no forwarded
#                  clock, two differential outputs, eight bits per output and LinkClk cycle
#   OWR_PF_RX      differential input with DDR input registers (PF_IO)
#
# Variables that the caller may set before sourcing the script:
#   owr_pf_data_rate  transmit sample rate in Mb/s, eight times LinkClk (default 800: LinkClk 100 MHz)
#   owr_pf_ref_freq   frequency of the reference clock in MHz (default 50); the high-speed I/O clock
#                     (owr_pf_data_rate / 2) must be an integer multiple of it
#
# Documentation: hdl/owr_front_end_polarfire/docs/architecture.md

if {![info exists owr_pf_data_rate]} { set owr_pf_data_rate 800 }
if {![info exists owr_pf_ref_freq]} { set owr_pf_ref_freq 50 }

set owr_pf_mult [expr {$owr_pf_data_rate / 2.0 / $owr_pf_ref_freq}]
if {$owr_pf_mult != int($owr_pf_mult)} {
    error "owr_iod.tcl: the high-speed I/O clock ($owr_pf_data_rate / 2 MHz) is not a multiple of $owr_pf_ref_freq MHz"
}
set owr_pf_mult [expr {int($owr_pf_mult)}]

# Cores of the Microchip IP repository (versions verified with owr_front_end_polarfire)
set owr_pf_cores {
    {Actel:SystemBuilder:PF_IOD_TX_CCC:1.0.131}
    {Actel:SystemBuilder:PF_IOD_GENERIC_TX:2.0.117}
    {Actel:SgCore:PF_IO:2.0.106}
}
foreach vlnv $owr_pf_cores {
    # A core already in the vault is not downloaded again
    if {[catch {download_core -vlnv $vlnv -location {www.microchip-ip.com/repositories/SgCore}} msg]} {
        puts "owr_iod.tcl: $vlnv not downloaded ($msg)"
    }
}

create_and_configure_core -core_vlnv {Actel:SystemBuilder:PF_IOD_TX_CCC:1.0.131} -component_name {OWR_PF_TX_CCC} \
    -params [list \
        "DATA_RATE:$owr_pf_data_rate" \
        "TX_CLK_TO_DATA:NO_FWD_CLOCK" \
        "RATIO:4" \
        "DATA_RATIO:4" \
        "CCC_PLL_MULTIPLIER:$owr_pf_mult" \
        "CCC_PLL_REF_FREQ:$owr_pf_ref_freq" \
        "EXPOSE_EXTRA_TRAINING_PORTS:false" \
        "PLL_ENABLE_OUTPUT_2:false" \
        "PLL_ENABLE_OUTPUT_3:false" \
        "PLL_ENABLE_DRI_IF:false" \
        "BCLKSCLK_TRN_DIR:BACKWARD" \
    ]

create_and_configure_core -core_vlnv {Actel:SystemBuilder:PF_IOD_GENERIC_TX:2.0.117} -component_name {OWR_PF_TX} \
    -params [list \
        "DATA_RATE:$owr_pf_data_rate" \
        "IO_NUMBER:2" \
        "TX_CLK_TO_DATA:NO_FWD_CLOCK" \
        "TX_DATA_DIFFERENTIAL:true" \
        "TX_CLK_DIFFERENTIAL:true" \
        "RATIO:4" \
        "DDR_MODE:DDR" \
        "TX_CLK_SOURCE:HS_IO_CLK" \
        "TX_INTERFACE_NAME:TX_DDRX_B" \
        "TX_DATA_BUS_MODE:TX_DATA_PER_IO" \
        "TX_OE_CONTROL:DISABLED" \
        "TX_MIPI_MODE:false" \
        "EXPOSE_DYNAMIC_DELAY_CTRL:false" \
        "SIMULATION_MODE:FULL" \
        "ENABLE_CLK_PATTERN_USER_CTRL:false" \
    ]

create_and_configure_core -core_vlnv {Actel:SgCore:PF_IO:2.0.106} -component_name {OWR_PF_RX} \
    -params [list \
        "DIFFERENTIAL:true" \
        "DIRECTION:1" \
        "INPUT_MODE:2" \
        "DYN_DELAY_LINE_EN:false" \
        "RX_CLKINV:0" \
        "DELAY_MODE:0" \
        "LVDS_FAILSAFE_EN:false" \
    ]
