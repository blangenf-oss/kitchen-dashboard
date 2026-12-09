/**
 * Kitchen dashboard calendar feed (Google Apps Script).
 *
 * Paste this into a new project at script.google.com while signed in as the
 * calendar owner, then Deploy > New deployment > Web app
 * (Execute as: Me, Who has access: Anyone). Put the web app URL in
 * config.json as "google_calendar_feed".
 *
 * It returns every event the owner sees in Google Calendar: her own calendars,
 * events she's invited to, and other people's calendars shared with her
 * (only the ones ticked in her calendar list). Declined events are left out.
 * Anyone with the URL can read the events, so keep it private.
 */
function doGet(e) {
  var days = Number((e && e.parameter && e.parameter.days) || 8);
  var start = new Date();
  start.setHours(0, 0, 0, 0);
  var end = new Date(start.getTime() + days * 86400000);
  var tz = Session.getScriptTimeZone();
  var out = [];
  CalendarApp.getAllCalendars().forEach(function (cal) {
    if (cal.isHidden() || !cal.isSelected()) return;
    cal.getEvents(start, end).forEach(function (ev) {
      try {
        if (ev.getMyStatus() === CalendarApp.GuestStatus.NO) return; // declined
      } catch (err) {}
      var allDay = ev.isAllDayEvent();
      out.push({
        title: ev.getTitle() || "(busy)",
        start: allDay ? Utilities.formatDate(ev.getAllDayStartDate(), tz, "yyyy-MM-dd") : ev.getStartTime().toISOString(),
        end: allDay ? Utilities.formatDate(ev.getAllDayEndDate(), tz, "yyyy-MM-dd") : ev.getEndTime().toISOString(),
        all_day: allDay,
        color: cal.getColor(),
        calendar: cal.getName()
      });
    });
  });
  return ContentService.createTextOutput(JSON.stringify(out)).setMimeType(ContentService.MimeType.JSON);
}
