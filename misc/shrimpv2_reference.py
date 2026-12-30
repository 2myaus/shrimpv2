"""Reference assembler and instruction interpreter used for shrimpv2_full.crust.

Python 3.9+, standard library only. Run without -O (checks use assertions):
    python3 shrimpv2_reference.py shrimpv2_full.crust
    python3 shrimpv2_reference.py shrimpv2_full.crust --baseline-only

The status mapping matches the revised low-word test suite;
file paths and command-line handling are portable.

Scope: a functional, instruction-level validation harness for this suite, with
read-only code at 0x1000 and ordinary data restricted to initialized bytes 8..999.
It is not a cycle-accurate model or a general platform/memory-controller emulator.
JALR FUNC is unsigned per Instruction Details; unsupported ESCP is a no-op.
All architectures use the base execution core; nonzero RA only tests the suite's
extension-skip path, not any implemented subarchitecture instructions.

Machine(binary, source, arch=0, mutation=None, ramfill=0xcc) exposes registers r,
RAM mem, PC pc, opcode/FUNC coverage, read-to-f counts, and completion result.
assemble(Path(...)) returns (binary, source_map, labels). Bytes 0..7 are GPIO:
word writes at 0 clear output bits whose data bits are 1; word writes at 4 set
those bits. gpio exposes the resulting 32-bit output; these write-only registers
cannot be read as RAM status. GPIO output byte 0 is result (0 pass, 1 fail,
255 reset-SP failure); byte 2 is state (0 initialized, 1 running, 2 stopped).
Bytes 1 and 3 stay zero. The model starts gpio at zero; the suite clears all bits
at initialization as well. State 2 stops execution and sets result to byte 0.
At state 2, r[2] (a0) holds the failed case ID, zero for success, or 0xFFFFFFFF
for reset-SP failure before case initialization. The ID is loaded from RAM
0x44 after preserving the actual and expected values at 0x48 and 0x4C.
status_history records [0, 1, 0, 2]: clearing running briefly yields state 0,
then one set write publishes stopped and result together. gpio_writes contains
(address, write_mask, resulting_output) tuples. Full-word GPIO writes are a
suite/device requirement, not an ISA-wide restriction. RAM data is at 8..999;
reset snapshots remain at 192..255.
Place the updated uncrust.py alongside this runner. It supplies the assembler
and expanded source listing, including LI32/LA and single-instruction aliases.
Every MEM address must be naturally aligned to its declared transfer width,
including reads to f. Misalignment assertions diagnose invalid test programs;
they do not specify an architectural trap for undefined misaligned accesses.
mem_lanes counts (FUNC, address modulo 4); read_f_addresses counts (FUNC, address).
The default run checks three reset IDs and 34 deliberately faulty ISA variants.
Rounding an address down to its transfer width is equivalent for aligned input
and is checked separately as an allowed implementation, not a fault.
A separate suppressed-read mutant demonstrates why read-to-f needs bus checks.
"""
from pathlib import Path
from collections import Counter
import argparse, struct, sys
from uncrust import assemble_with_listing
REGS=['sp','ra','a0','a1','a2','a3','a4','s0','s1','s2','s3','s4','s5','t0','t1','f']; RID={x:i for i,x in enumerate(REGS)}
OP=['AND','OR','XOR','ADD','ADDI','SUB','BGE','BEZI','SRA','SRAI','MEM','ADDSI','JALR','LI','BNEZI','ESCP']
M=0xffffffff

def signed(n,bits=32):
    n&=(1<<bits)-1
    return n-(1<<bits) if n>>(bits-1) else n

def assemble(path):
    """Assemble readable crust and retain its expanded instruction source map."""
    return assemble_with_listing(Path(path).read_text())

class Machine:
    def __init__(self,binary,source,arch=0,mutation=None,ramfill=0xcc):
        self.code=binary; self.source=source; self.mem=bytearray([ramfill]*1000); self.r=[0]*16; self.r[1]=arch; self.r[15]=M
        self.pc=0x1000; self.steps=0; self.result=None; self.ops=Counter(); self.funcs=Counter(); self.read_f=Counter(); self.mutation=mutation
        self.mem_lanes=Counter(); self.read_f_addresses=Counter()
        self.initialized=bytearray(1000); self.gpio=0; self.status_history=[]; self.gpio_writes=[]; self.highest_data=-1; self.min_data=1000; self.visited=set(); self.write_events=0
    def load(self,addr,width):
        assert width in (1,2,4) and addr%width==0,('misaligned model read',hex(self.pc),hex(addr),width,self.case())
        assert 8<=addr and addr+width<=1000,('read bounds / GPIO registers are not RAM status',hex(self.pc),hex(addr),width,self.case())
        assert all(self.initialized[addr:addr+width]),('uninitialized read',hex(self.pc),addr,width,self.case())
        return int.from_bytes(self.mem[addr:addr+width],'little')
    def store(self,addr,width,value):
        assert width in (1,2,4) and addr%width==0,('misaligned model write',hex(self.pc),hex(addr),width,self.case())
        if 0<=addr<8:
            assert addr in (0,4) and width==4,('GPIO word access',addr,width)
            value &= M
            if addr==0: self.gpio &= ~value & M
            else: self.gpio |= value
            state=(self.gpio>>16)&255
            assert state in (0,1,2),('invalid run state',state)
            assert self.gpio&0xff00ff00==0,('reserved GPIO output bytes',hex(self.gpio))
            self.status_history.append(state)
            self.gpio_writes.append((addr,value,self.gpio))
            if state==2: self.result=self.gpio&255
            return
        assert addr>=8,('reserved GPIO range',hex(self.pc),addr,width,self.case())
        assert 0<=addr and addr+width<=1000,('write bounds',hex(self.pc),hex(addr),width,self.case())
        self.mem[addr:addr+width]=(value&((1<<(8*width))-1)).to_bytes(width,'little')
        self.initialized[addr:addr+width]=bytes([1]*width)
        self.highest_data=max(self.highest_data,addr+width-1); self.min_data=min(self.min_data,addr); self.write_events+=1
    def case(self): return int.from_bytes(self.mem[68:72],'little')
    def run(self,limit=200000):
        while self.result is None:
            assert self.steps<limit,('watchdog',hex(self.pc),self.case())
            assert self.pc in self.source,('PC outside program',hex(self.pc),self.case())
            pc=self.pc; pos=pc-0x1000; w=int.from_bytes(self.code[pos:pos+2],'little'); op=w>>12; a=(w>>8)&15; b=(w>>4)&15; c=w&15; imm=signed((w>>4)&255,8)
            A=self.r[a]; B=self.r[b]; C=self.r[c]; nxt=(pc+2)&M; out=None; m=self.mutation
            self.ops[OP[op]]+=1; self.visited.add(pc); self.steps+=1
            if op==0: out=A&B if m!='and_or' else A|B
            elif op==1: out=A|B if m!='or_xor' else A^B
            elif op==2: out=A^B if m!='xor_or' else A|B
            elif op==3: out=A+B if m!='add_sub' else A-B
            elif op==4: out=C+(imm if m!='addi_unsigned' else (w>>4)&255)
            elif op==5: out=A-B if m!='sub_reverse' else B-A
            elif op==6:
                taken=(signed(A)>=signed(B)) if m!='bge_unsigned' else A>=B
                if taken:
                    nxt=pc+2+(C if m!='bge_scaled' else 2*C)
                    if m=='bge_no_plus2': nxt-=2
                    out=pc+2 if m!='bge_bad_link' else pc
                elif m=='bge_always_link': out=pc+2
            elif op==7:
                if C==0:
                    nxt=pc+2+2*imm
                    if m=='bezi_no_plus2': nxt-=2
                    if m!='bezi_no_link': out=pc+2
                elif m=='bezi_always_link': out=pc+2
            elif op==8:
                count=signed(B)
                if m=='sra_mask_count': count=B&31
                if count>=32: out=M if A&0x80000000 else 0
                elif count<=-32: out=0
                elif count<0: out=A<<-count
                else: out=(A if m=='sra_logical' else signed(A))>>count
            elif op==9:
                count=imm
                if m=='srai_mask_count': count=(w>>4)&31
                if count>=32: out=M if C&0x80000000 else 0
                elif count<=-32: out=0
                elif count<0: out=C<<-count
                else: out=(C if m=='srai_logical' else signed(C))>>count
            elif op==10:
                self.funcs[('MEM',a)]+=1
                width=[1,2,4,4][a&3]
                assert B%width==0,('misaligned MEM in test program',hex(pc),hex(B),width,self.case())
                self.mem_lanes[(a,B&3)]+=1
                if m=='mem_width3_half' and a&3==3: width=2
                address=B
                if m=='mem_align_down': address &= ~(width-1)
                if (m=='mem_read_word_lane0' and not a&8) or (m=='mem_write_word_lane0' and a&8): address &= ~3
                if a&8:
                    if m=='mem_write_signbit_noop' and a&4: pass
                    else:
                        data=C
                        if m=='mem_big_endian': data=int.from_bytes((C&((1<<(width*8))-1)).to_bytes(width,'little'),'big')
                        self.store(address,width,data)
                else:
                    if m=='mem_discard_no_read' and c==15: pass
                    else:
                        out=self.load(address,width)
                        if c==15:
                            self.read_f[a]+=1
                            self.read_f_addresses[(a,address)]+=1
                        if m=='mem_big_endian': out=int.from_bytes(out.to_bytes(width,'little'),'big')
                        if a&4 and width<4 and m!='mem_no_sign_extend': out=signed(out,width*8)
            elif op==11: out=(C<<8)+((w>>4)&255 if m!='addsi_signed' else imm)
            elif op==12:
                self.funcs[('JALR',a)]+=1
                nxt=B+2*(a if m!='jalr_signed_func' else signed(a,4)); out=pc+2
                if m=='jalr_alias_new_base' and b==c: nxt=out+2*a
                if m=='jalr_bad_link': out=pc
            elif op==13: out=imm if m!='li_unsigned' else ((w>>4)&255)
            elif op==14:
                if C!=0:
                    nxt=pc+2+2*imm
                    if m=='bnezi_link': out=pc+2
                    if m=='bnezi_no_plus2': nxt-=2
            elif op==15:
                self.funcs[('ESCP',a)]+=1
                if m=='escp_clobber' and a==9: out=0
            if out is not None and (c!=15 or m=='f_writable'): self.r[c]=out&M
            if m!='f_writable': self.r[15]=M
            self.pc=(nxt&M) if m=='pc_odd_not_masked' else ((nxt&M)&~1)
        return self.result

def check_completion(machine):
    """Check a0 after the suite publishes stopped GPIO status."""
    assert machine.result in (0,1,255) and (machine.gpio>>16)&255==2
    expected=0 if machine.result==0 else M if machine.result==255 else machine.case()
    assert machine.r[RID['a0']]==expected,('completion a0',machine.r[RID['a0']],expected)

def check_failure_reporting(binary,source,labels):
    """Exercise the epilogue independently of faults in instructions it uses."""
    for case_id in (1,2251,2476):
        machine=Machine(binary,source)
        machine.pc=labels['failure']; machine.gpio=1<<16
        machine.status_history=[0,1]
        machine.store(68,4,case_id)
        machine.r[RID['a0']]=0x89abcdef; machine.r[RID['a1']]=0x76543210
        assert machine.run()==1
        check_completion(machine)
        assert machine.load(72,4)==0x89abcdef and machine.load(76,4)==0x76543210
        assert machine.load(64,4)==2 and machine.gpio==0x00020001
        assert machine.status_history==[0,1,0,2]
    machine=Machine(binary,source); machine.r[RID['sp']]=1
    assert machine.run()==255
    check_completion(machine)
    assert machine.status_history==[0,1,0,2] and machine.gpio==0x000200ff
    print('PASS: failure IDs in a0, preserved RAM diagnostics, and reset-SP sentinel.')

def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('source', nargs='?', type=Path, default=Path(__file__).with_name('shrimpv2_full.crust'), help='crust suite (default: sibling shrimpv2_full.crust)')
    parser.add_argument('--baseline-only', action='store_true', help='skip the deliberate-fault experiments')
    parser.add_argument('--bin-output', type=Path, help='optionally write the assembled little-endian code image')
    args=parser.parse_args(argv)
    if not __debug__:
        parser.error('run without Python -O; this harness uses assertions')
    binary,src,labels=assemble(args.source)
    if args.bin_output is not None: args.bin_output.write_bytes(binary)
    print(f'Assembled {len(binary)} bytes, {len(src)} instructions, {len(labels)} labels')
    for arch in [0,0x12345678,0xffffffff]:
        machine=Machine(binary,src,arch=arch,ramfill=0xcc if not arch else 0x53)
        result=machine.run()
        check_completion(machine)
        print('RUN',hex(arch),'result',result,'steps',machine.steps,'case',machine.case(),'report',list(struct.unpack('<8I',machine.mem[64:96])),'data max',machine.highest_data)
        if result!=0:
            case=machine.case(); print('FAIL CASE',case)
            sys.exit(1)
        assert machine.status_history==[0,1,0,2],machine.status_history
        assert machine.gpio==0x00020000
        assert machine.load(64,4)==1
        assert machine.load(80,4)==(1 if arch==0 else 0)
        if arch==0:
            assert set(machine.ops)==set(OP)
            for op,ran in [('MEM',16),('JALR',16),('ESCP',16)]:
                assert {f for (o,f) in machine.funcs if o==op}==set(range(ran))
            assert machine.read_f==Counter({func:2 for func in range(8)})
            assert machine.read_f_addresses==Counter({(func,256+[1,2,0,0][func&3]):2 for func in range(8)})
            for func in range(16):
                width=[1,2,4,4][func&3]
                assert {lane for f,lane in machine.mem_lanes if f==func}==set(range(0,4,width)),('MEM lane coverage',func)
    check_failure_reporting(binary,src,labels)
    if args.baseline_only:
        print('PASS: baseline runs and instruction/FUNC/aligned-lane/read-to-f coverage.')
        return 0
    mutations=['and_or','or_xor','xor_or','add_sub','addi_unsigned','sub_reverse','bge_unsigned','bge_scaled','bge_no_plus2','bge_bad_link','bge_always_link','bezi_no_plus2','bezi_no_link','bezi_always_link','sra_mask_count','sra_logical','srai_mask_count','srai_logical','mem_width3_half','mem_read_word_lane0','mem_write_word_lane0','mem_write_signbit_noop','mem_big_endian','mem_no_sign_extend','addsi_signed','jalr_signed_func','jalr_alias_new_base','jalr_bad_link','li_unsigned','bnezi_link','bnezi_no_plus2','escp_clobber','f_writable','pc_odd_not_masked']
    for mutation in mutations:
        machine=Machine(binary,src,mutation=mutation)
        try:
            result=machine.run(); detected=result!=0; why=f'exit={result}'
        except (AssertionError,OverflowError) as exc:
            detected=True; why=str(exc)
        else:
            check_completion(machine)
        print('MUTANT',mutation,'detected' if detected else 'SURVIVED','case',machine.case(),why)
        assert detected,mutation
    # Alignment rounding has no effect on any legal access.
    m=Machine(binary,src,mutation='mem_align_down'); assert m.run()==0
    check_completion(m)
    assert m.status_history==[0,1,0,2] and m.gpio==0x00020000
    print('PASS: transfer-width address rounding is equivalent for aligned accesses.')
    # RAM cannot reveal a suppressed read-to-f; a transaction monitor can.
    m=Machine(binary,src,mutation='mem_discard_no_read'); assert m.run()==0; assert not m.read_f
    check_completion(m)
    print('PASS: all runs, coverage, and observable mutations; bus monitor required for suppressed read-to-f.')

    return 0

if __name__=='__main__':
    raise SystemExit(main())
