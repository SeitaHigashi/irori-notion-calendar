import QtQuick

// AI tool notion-calendar.add_event.
QtObject {
  required property var api
  function run(args, reply) { api.state.add(args, reply); }
}
