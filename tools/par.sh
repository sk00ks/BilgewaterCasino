#!/bin/bash
# Run a sim on many seeds at once and average its RTP lines.
# usage: ./par.sh sim_x.lua <spins per proc> <buys per proc> <procs> [extra args...]
SIM=$1; N=$2; B=$3; P=$4; shift 4
D=$(mktemp -d)
for k in $(seq 1 $P); do node run.js $SIM $N $((1000 + k * 7919)) $B "$@" > $D/$k.txt 2>&1 & done
wait
node -e '
const fs=require("fs"),d=process.argv[1];const acc={};
for(const f of fs.readdirSync(d)){let mode="";for(const l of fs.readFileSync(d+"/"+f,"utf8").split("\n")){
 let m=l.match(/^=== (\S+)/);if(m)mode=m[1];
 m=l.match(/^RTP\s+([\d.]+)%/);if(m){(acc[mode]=acc[mode]||[]).push(+m[1]);}
 m=l.match(/^(\S+)\s+buy\s.*RTP at \d+x: ([\d.]+)%/);if(m){(acc[m[1]+" buy"]=acc[m[1]+" buy"]||[]).push(+m[2]);}
 m=l.match(/^bonus buy.*RTP at \d+x: ([\d.]+)%/);if(m){(acc["bonus buy"]=acc["bonus buy"]||[]).push(+m[1]);}
 m=l.match(/^(\w+)\s+avg\s+([\d.]+)x.*RTP ([\d.]+)%/);if(m){(acc[m[1]]=acc[m[1]]||[]).push(+m[3]);}
}}
for(const k in acc){const a=acc[k];const mu=a.reduce((x,y)=>x+y,0)/a.length;const sd=Math.sqrt(a.reduce((x,y)=>x+(y-mu)**2,0)/Math.max(1,a.length-1));
console.log(k.padEnd(12),"mean",mu.toFixed(2)+"%","+/-",(1.96*sd/Math.sqrt(a.length)).toFixed(2),"(n="+a.length+")");}' $D
rm -rf $D
