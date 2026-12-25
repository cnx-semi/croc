# From a clean checkout to a GDS you can submit

```sh
source /opt/tools/env.sh                        # tools and PDK
(cd yosys    && ./run_synthesis.sh --synth)
(cd openroad && ./run_backend.sh --all)
./run_tapeout.sh                                # all checks, then tapeout/
make -C sw && verilator/run_routed_netlist.sh   # programs on the routed netlist
```

`run_tapeout.sh` stops at the first check that fails. It writes `tapeout/` only if
every stage has passed on exactly this layout (compared by checksum). Progress is in
`tapeout-logs/status.txt`; `--from <stage>` resumes. `tapeout/MANIFEST.txt` holds
the chip size, PDK and design commits, and tool versions.

| Stage | Passes if |
| --- | --- |
| `pnr` | no error in the OpenROAD logs, 0 routing violations, power grid connected |
| `sta` | setup and hold met at ss, tt and ff with RC extracted from the routed wires |
| `gds` | GDS, pad exits, seal ring and fill are written |
| `drc` | full KLayout DRC: 0 findings, recommended rules, density and antenna included |
| `precheck` | IHP's minimal pre-check: 0 findings |
| `lvs` | layout and netlist match ([LVS.md](LVS.md)) |

## Specification

| | |
| --- | --- |
| Process | IHP SG13CMOS5L, 1.2 V core, 3.3 V IO |
| Chip | 2046 x 2046 um with seal ring, 64 bond pads |
| System clock | 50 MHz at every corner (1.08 V 125 C to 1.32 V -40 C) |
| JTAG clock | 33 MHz |

### Why 50 MHz and not 100 MHz

The flow used to report 100 MHz as met. It estimated wires from the LEF values,
which have no coupling capacitance and are about half of the real load, and it
never looked at the slow corner. With extracted RC that layout reached 86 MHz at tt
and 55 MHz at ss, and had a hold violation at ss. Now the wire RC in
`init_tech_sg13cmos5l.tcl` is fitted to the extraction, and ss is part of
placement, clock tree and routing.

JTAG: TDO has half a clock period, and its pad alone takes 5.2 ns at ss with 15 pF.

## Known limits

- **External pins:** the constraints assume 15 pF on every output. The IO library
  limits are lower (2.1 to 4.2 pF, set by a 1.2 ns edge), so all 71 pin checks for
  load and slew are reported. The edges are slow (about 5 ns at ss), the delay is
  included in the timing.
- **RC model:** the PDK ships one extraction rule file (nominal, taken over from the
  7-layer process), so there are no RC corners. TopMetal1 is modelled as Metal5;
  it carries about 0.1 % of the signal wiring.
- **Not checked by this flow:** IR drop and electromigration, metal fill in the
  extraction, on-chip variation derating.
- **LVS:** KLayout's top-level matcher needs the structural check as a second
  step, see [LVS.md](LVS.md).

## Before you submit

1. Ask the organiser: is 2046 x 2046 um accepted? For a 2000 x 2000 um slot,
   use `PAD_EXIT_SHIFT_UM=0 SEAL_RING_SPACE=42 ./run_tapeout.sh`: the `drc` stage then
   stops on 873 recommended-only `Pad.*` findings, which need a waiver.
2. Package, bonding diagram and pad list agreed with the assembly house.
3. Send the files in `tapeout/` with `MANIFEST.txt` and `SHA256SUMS`.
