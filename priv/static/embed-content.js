/*
  Project: Unfathomably ActivityPub embeds
  File: embed-content.js
  Purpose: Report the rendered height of an embedded status to its parent.
  Responsibilities: Handle parent sizing requests and report layout changes.
  Does not contain: Host-page iframe discovery or status rendering.
*/
(function () {
  'use strict'

  var parentWindow = window.parent

  if (parentWindow === window) {
    return
  }

  var parentId = null
  var lastHeight = null

  var validId = function (id) {
    return typeof id === 'number' && id >= 0 && Math.floor(id) === id
  }

  var updateHeight = function () {
    if (parentId === null) {
      return
    }

    window.requestAnimationFrame(function () {
      var height = document.documentElement.scrollHeight

      if (typeof height !== 'number' || !isFinite(height) || height < 0) {
        return
      }

      height = Math.ceil(height)

      if (height === lastHeight) {
        return
      }

      lastHeight = height
      parentWindow.postMessage({
        type: 'setHeightPleromaEmbed',
        id: parentId,
        height: height
      }, '*')
    })
  }

  window.addEventListener('message', function (event) {
    var data = event.data || {}

    if (event.source !== parentWindow || data.type !== 'setHeightPleromaEmbed' || !validId(data.id)) {
      return
    }

    parentId = data.id
    lastHeight = null
    updateHeight()
  })

  window.addEventListener('load', updateHeight)
  document.addEventListener('load', updateHeight, true)

  [].forEach.call(document.querySelectorAll('details.nsfw'), function (details) {
    details.addEventListener('toggle', updateHeight)
  })
})()
/* end of embed-content.js */
