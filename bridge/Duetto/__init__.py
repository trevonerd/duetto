"""Duetto experimental Control Surface entry point for Live 12."""


def create_instance(c_instance):
    # Only Live provides _Framework. Keep boundary helpers importable in tests.
    from _Framework.ControlSurface import ControlSurface
    from .session import Session

    class Duetto(ControlSurface):
        def __init__(self, instance):
            self._probe = None
            super().__init__(instance)
            self._probe = Session(self.song(), log=self.log_message)

        def update_display(self):
            super().update_display()
            if self._probe is not None:
                self._probe.tick()

        def disconnect(self):
            try:
                if self._probe is not None:
                    self._probe.close()
                    self._probe = None
            finally:
                super().disconnect()

    return Duetto(c_instance)
