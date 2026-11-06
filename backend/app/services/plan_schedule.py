from datetime import timedelta

_WEEKDAYS = ('monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday')


def weekday_index(value):
    if type(value) is int:
        return value if 0 <= value <= 6 else None
    if isinstance(value, str):
        value = value.strip().lower()
        for index, name in enumerate(_WEEKDAYS):
            if value in (name, name[:3], str(index)):
                return index
    return None


def scheduled_on(item, day):
    days = item.get('days_of_week') or []
    return (item.get('frequency') != 'weekly' or not days
            or any(weekday_index(value) == day.weekday() for value in days))


def occurrence_start(item, day):
    if flexible_weekly(item):
        return day - timedelta(days=day.weekday())
    return day


def occurrence_window(item, day):
    start = occurrence_start(item, day)
    return start, start + timedelta(days=7 if flexible_weekly(item) else 1)


def flexible_weekly(item):
    return item.get('frequency') == 'weekly' and not item.get('days_of_week')
