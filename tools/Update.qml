import QtQuick

// AI tool notion-calendar.update_event.
QtObject {
  required property var api
  function run(args, reply) { api.state.update(args, reply); }
}
