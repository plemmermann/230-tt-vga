#!/usr/bin/env bash
# VGA 640x480@60 needs a 25.175 MHz pixel clock; the board does not read clock_hz from info.yaml
tt-fpga configure --port /dev/ttyACM0 --upload --set-default --clockrate 25175000
