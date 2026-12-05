#!/usr/bin/env python3
"""Trusted host bridge for Flatpak; argv and environment never enter a shell."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
import tempfile


def identity(pid):
    try:
        stat = Path(f'/proc/{pid}/stat').read_text()
        fields = stat[stat.rfind(')') + 2:].split()
        if fields[0] == 'Z':
            return None
        return Path('/proc/sys/kernel/random/boot_id').read_text().strip() + ':' + fields[19]
    except OSError:
        return None


def write(path, value):
    with tempfile.NamedTemporaryFile(mode='w', dir=Path(path).parent, delete=False) as temporary:
        json.dump(value, temporary)
        temporary.flush()
        os.fsync(temporary.fileno())
    try:
        os.replace(temporary.name, path)
    finally:
        if os.path.exists(temporary.name):
            os.unlink(temporary.name)


def _prepare_dbus_proxy(config):
    socket_path = Path(config['socket'])
    run_dir = socket_path.parent
    os.makedirs(run_dir.parent, mode=0o700, exist_ok=True)
    os.chmod(run_dir.parent, 0o700)
    os.makedirs(run_dir, mode=0o700, exist_ok=True)
    os.chmod(run_dir, 0o700)
    if os.path.lexists(socket_path):
        os.unlink(socket_path)
    proxy = subprocess.Popen(
        [config['executable'], config['upstream'], str(socket_path), *config['arguments']],
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        if os.path.lexists(socket_path):
            return proxy, socket_path
        if proxy.poll() is not None:
            detail = proxy.stderr.read().decode(errors='replace').strip()
            raise RuntimeError(f'xdg-dbus-proxy exited early: {detail}')
        time.sleep(0.02)
    proxy.terminate()
    raise RuntimeError('Timed out waiting for xdg-dbus-proxy socket')


def _cleanup_dbus_proxy(proxy, socket_path):
    if proxy is not None:
        try:
            if proxy.stdin is not None:
                proxy.stdin.close()
        except OSError:
            pass
        try:
            proxy.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            proxy.terminate()
            try:
                proxy.wait(timeout=0.5)
            except subprocess.TimeoutExpired:
                proxy.kill()
                proxy.wait(timeout=0.5)
    if socket_path is not None:
        try:
            if os.path.lexists(socket_path):
                os.unlink(socket_path)
        except OSError:
            pass
        try:
            os.rmdir(socket_path.parent)
        except OSError:
            pass


def launch(request_path):
    request = json.loads(Path(request_path).read_text())
    if os.getuid() == 0:
        raise ValueError('Launching as root is prohibited')
    proxy = None
    socket_path = None
    child = None
    child_env = dict(request['environment'])
    dbus_config = request.get('dbusProxy')
    try:
        if dbus_config:
            proxy, socket_path = _prepare_dbus_proxy(dbus_config)
            child_env['DBUS_SESSION_BUS_ADDRESS'] = f'unix:path={socket_path}'
        child = subprocess.Popen([request['executable']] + request['arguments'],
                                 cwd=request['workingDirectory'], env=child_env,
                                 stdin=subprocess.DEVNULL, start_new_session=True)
        state = {'pid': child.pid, 'identity': identity(child.pid), 'running': True, 'heartbeat': time.time()}
        while child.poll() is None:
            state['heartbeat'] = time.time()
            write(request['status'], state)
            time.sleep(0.2)
        state.update(running=False, exitCode=child.returncode, heartbeat=time.time())
        write(request['status'], state)
        return child.returncode if child.returncode >= 0 else 128 - child.returncode
    finally:
        if child is not None and child.poll() is None:
            os.killpg(child.pid, signal.SIGTERM)
        _cleanup_dbus_proxy(proxy, socket_path)


def main():
    if sys.argv[1] == 'launch':
        return launch(sys.argv[2])
    if sys.argv[1] == 'signal':
        pid = int(sys.argv[2])
        if identity(pid) != sys.argv[3]:
            raise ValueError('Process identity changed')
        os.killpg(pid, signal.SIGKILL if sys.argv[4] == 'force' else signal.SIGTERM)
        return 0
    raise ValueError('Invalid operation')


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
