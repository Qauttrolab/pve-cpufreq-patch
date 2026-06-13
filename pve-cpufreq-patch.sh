#!/bin/bash
# =============================================================================
# Proxmox VE – CPU Frequency Patch
# Shows current CPU frequency (MHz) next to CPU model in the WebGUI
# Updates every 2 seconds | Works with Intel & AMD
# =============================================================================
# Run after every pve-manager / proxmox-widget-toolkit update!
# Usage: bash pve-cpufreq-patch.sh
# =============================================================================

set -e

echo ""
echo "  Proxmox CPU Frequency Patch"
echo "  ==========================="
echo ""

# --- 1. Backend: Add current CPU frequency to API response ---
echo "[1/3] Backend: CPU frequency in API response..."
python3 << 'PYEOF'
old = '        $res->{cpuinfo} = PVE::ProcFSTools::read_cpuinfo();'
new = """        my $_cc = PVE::ProcFSTools::read_cpuinfo();
        my $_ci = { %{$_cc} };
        my $_cf = `awk '{s+=\\$1;n++}END{printf "%.0f",s/n/1000}' /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null`;
        chomp($_cf);
        $_ci->{cur_mhz} = int($_cf || 0);
        $res->{cpuinfo} = $_ci;"""
p = '/usr/share/perl5/PVE/API2/Nodes.pm'
c = open(p).read()
if old in c:
    open(p, 'w').write(c.replace(old, new, 1))
    print('       [OK] Backend patched')
else:
    print('       [SKIP] Backend already patched')
PYEOF

# --- 2. Frontend: Display frequency next to CPU model ---
echo "[2/3] Frontend: Frequency display..."
python3 << 'PYEOF'
old = """        render_cpu_model: function (cpu) {
            let socketText = cpu.sockets > 1 ? gettext('Sockets') : gettext('Socket');
            return `${cpu.cpus} x ${cpu.model} (${cpu.sockets.toString()} ${socketText})`;
        },"""
new = """        render_cpu_model: function (cpu) {
            let socketText = cpu.sockets > 1 ? gettext('Sockets') : gettext('Socket');
            let freqStr = cpu.cur_mhz ? ' @ ' + cpu.cur_mhz + ' MHz' : '';
            return `${cpu.cpus} x ${cpu.model} (${cpu.sockets.toString()} ${socketText})${freqStr}`;
        },"""
p = '/usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js'
c = open(p).read()
if old in c:
    open(p, 'w').write(c.replace(old, new, 1))
    print('       [OK] Frontend patched')
else:
    print('       [SKIP] Frontend already patched')
PYEOF

# --- 3. Polling: Reduce interval from 5s to 2s ---
echo "[3/3] Polling: 5s -> 2s..."
python3 << 'PYEOF'
p = '/usr/share/pve-manager/js/pvemanagerlib.js'
c = open(p).read()
if 'interval: 5000,' in c:
    open(p, 'w').write(c.replace('interval: 5000,', 'interval: 2000,', 1))
    print('       [OK] Polling -> 2s')
else:
    print('       [SKIP] Polling already patched')
PYEOF

# --- Restart services ---
echo ""
echo "Restarting pvedaemon & pveproxy..."
systemctl restart pvedaemon pveproxy

echo ""
echo "  Done! Hard-reload your browser: Ctrl+Shift+R"
echo ""
