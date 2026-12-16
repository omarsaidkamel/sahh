import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gtk

window = Gtk.Window(title='Sahh external correction test')
window.set_default_size(500, 100)
entry = Gtk.Entry()
entry.set_text('hgsghl ugd;l')
window.add(entry)
window.show_all()
entry.grab_focus()
entry.select_region(0, -1)
window.connect('destroy', Gtk.main_quit)
Gtk.main()
