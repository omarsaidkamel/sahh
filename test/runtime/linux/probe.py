import json
import os
from pathlib import Path
import shutil
import subprocess
import time

import gi
import pyatspi

gi.require_version('Gdk', '3.0')
from gi.repository import Gdk, Gio

RESULTS = Path('/home/tester/results')
RESULTS.mkdir(exist_ok=True)
for command in ('flutter', 'dart', 'clang', 'gcc'):
    assert shutil.which(command) is None, f'Unexpected development tool: {command}'


def wait_for(check, description, timeout=25):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        try:
            value = check()
            if value:
                return value
        except Exception as error:
            last = error
        time.sleep(0.15)
    raise AssertionError(f'Timed out: {description}; last error: {last}')


def nodes():
    pending = [pyatspi.Registry.getDesktop(0)]
    result = []
    while pending:
        node = pending.pop()
        result.append(node)
        try:
            pending.extend(list(node))
        except Exception:
            pass
    return result


def find(name):
    return next((node for node in nodes() if node.name == name), None)


def find_text(expected):
    for node in nodes():
        if node.name == expected:
            return node
        if node.getRoleName() == 'text':
            try:
                if node.queryText().getText(0, -1) == expected:
                    return node
            except Exception:
                pass
    return None


def click(node):
    action = node.queryAction()
    assert action.nActions > 0, f'No accessible action: {node.name}'
    assert action.doAction(0), f'Accessible action failed: {node.name}'


def key(*keys):
    subprocess.run(['xdotool', 'key', '--clearmodifiers', *keys], check=True)


def snapshot(name):
    window = Gdk.get_default_root_window()
    image = Gdk.pixbuf_get_from_window(window, 0, 0, window.get_width(), window.get_height())
    image.savev(str(RESULTS / f'{name}.png'), 'png', [], [])
    (RESULTS / f'{name}-accessibility.json').write_text(json.dumps([
        {'name': node.name, 'role': node.getRoleName()} for node in nodes()
    ], ensure_ascii=False, indent=2))


def run_application(executable, label):
    profile = Path('/tmp') / f'sahh-{label}'
    environment = os.environ.copy()
    environment.update({
        'XDG_CONFIG_HOME': str(profile / 'config'),
        'XDG_STATE_HOME': str(profile / 'state'),
        'XDG_CACHE_HOME': str(profile / 'cache'),
        'PATH': '/usr/bin:/bin',
    })
    for location in ('config', 'state', 'cache'):
        (profile / location).mkdir(parents=True, exist_ok=True)
    stdout = (RESULTS / f'{label}-stdout.log').open('w')
    stderr = (RESULTS / f'{label}-stderr.log').open('w')
    process = subprocess.Popen([str(executable)], cwd='/tmp', env=environment, stdout=stdout, stderr=stderr)
    helper = None
    report = {'label': label, 'sdkAbsent': True, 'networkDisabled': True}
    try:
        def ready():
            assert process.poll() is None, f'Process exited with {process.returncode}'
            return find('المحول')
        converter = wait_for(ready, 'rendered dashboard')
        report['startup'] = True
        click(converter)
        field = wait_for(lambda: next((n for n in nodes() if n.getRoleName() in ('text', 'entry') and 'النص الأصلي' in n.name), None), 'manual converter input')
        time.sleep(0.5)
        print('Input actions:', [field.queryAction().getName(i) for i in range(field.queryAction().nActions)], flush=True)
        click(field)
        subprocess.run(['xdotool', 'type', '--clearmodifiers', '--delay', '20', 'hgsghl ugd;l'], check=True)
        wait_for(lambda: find_text('السلام عليكم'), 'English-layout to Arabic conversion')
        click(wait_for(lambda: find('نسخ النتيجة'), 'copy result button'))
        wait_for(lambda: subprocess.check_output(['xclip', '-o', '-selection', 'clipboard'], text=True) == 'السلام عليكم', 'copied Arabic result')
        report['manualConversionAndCopy'] = True
        click(find('اجعل النتيجة هي الأصل'))
        wait_for(lambda: find_text('hgsghl ugd;l'), 'Arabic to English-layout conversion')
        report['reverseConversion'] = True
        snapshot(label)

        helper = subprocess.Popen(['python3', '/runtime/external_entry.py'], stdout=stdout, stderr=stderr)
        wait_for(lambda: find('Sahh external correction test'), 'external editable application')
        external = wait_for(lambda: next((n for n in nodes() if n.getRoleName() == 'text' and n.name == '' and 'hgsghl' in n.queryText().getText(0, -1)), None), 'external entry text')
        external.queryComponent().grabFocus()
        key('ctrl+a')
        subprocess.run(['xdotool', 'keydown', 'ctrl', 'keydown', 'alt', 'keydown', 'space'], check=True)
        time.sleep(0.25)
        subprocess.run(['xdotool', 'keyup', 'space', 'keyup', 'alt', 'keyup', 'ctrl'], check=True)
        wait_for(lambda: external.queryText().getText(0, -1) == 'السلام عليكم', 'global selected-text correction')
        report['x11SelectedTextCorrection'] = True
        key('Right')
        key('ctrl+alt+space')
        time.sleep(2.4)
        assert external.queryText().getText(0, -1) == 'السلام عليكم'
        assert subprocess.check_output(['xclip', '-o', '-selection', 'clipboard'], text=True) == 'السلام عليكم'
        report['emptySelectionPreservesClipboard'] = True
        helper.terminate()
        helper.wait(timeout=5)
        helper = None

        key('ctrl+alt+s')
        wait_for(lambda: find('المحول'), 'show application shortcut')
        startup = profile / 'state/sahh/startup.log'
        if startup.exists():
            shutil.copy2(startup, RESULTS / f'{label}-startup.log')
            assert not startup.read_text().strip(), 'Application startup errors were logged'
        report['passed'] = True
    except Exception as error:
        report['passed'] = False
        report['error'] = str(error)
        try:
            snapshot(f'{label}-failure')
        except Exception as snapshot_error:
            print('Snapshot failed:', snapshot_error, flush=True)
        raise
    finally:
        if helper and helper.poll() is None:
            helper.terminate()
            helper.wait(timeout=5)
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=5)
        stdout.close()
        stderr.close()
        (RESULTS / f'{label}-report.json').write_text(json.dumps(report, indent=2))
        print(json.dumps(report), flush=True)


display = subprocess.Popen(['Xvfb', ':99', '-screen', '0', '1280x900x24', '-nolisten', 'tcp'])
wait_for(lambda: subprocess.run(['xdpyinfo'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0, 'virtual display')
Gdk.init([])
manager = subprocess.Popen(['openbox'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
Gio.Settings.new('org.gnome.desktop.interface').set_boolean('toolkit-accessibility', True)
try:
    run_application(Path('/opt/sahh/smart_language'), 'deb')
    portable = Path('/home/tester/portable')
    portable.mkdir(exist_ok=True)
    archive = next(Path('/packages').glob('*.tar.gz'))
    subprocess.run(['tar', '-xzf', str(archive), '-C', str(portable)], check=True)
    run_application(portable / 'Sahh/smart_language', 'portable')
finally:
    manager.terminate()
    display.terminate()
