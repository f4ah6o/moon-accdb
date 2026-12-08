# ADR-0006: Points as the IR length unit
Status: accepted. 1 pt = 20 twips exactly, so SaveAsText twips convert with no rounding and back
(tested). mm would not (25.4/1440 does not terminate). Paper size keeps `page_mm` for people.
