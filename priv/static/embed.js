/*
  Project: Unfathomably ActivityPub embeds
  File: embed.js
  Purpose: Size embedded status iframes in their host page.
  Responsibilities: Initialize iframe sizing and accept messages from the
  matching child frame only.
  Does not contain: Status rendering or child-frame sizing logic.
*/
(function () {
  'use strict'

  var ready = function (loaded) {
    if (['interactive', 'complete'].indexOf(document.readyState) !== -1) {
      loaded()
    } else {
      document.addEventListener('DOMContentLoaded', loaded)
    }
  }

  var validId = function (id) {
    return typeof id === 'number' && id >= 0 && Math.floor(id) === id
  }

  var validHeight = function (height) {
    return typeof height === 'number' && isFinite(height) && height >= 0
  }

  ready(function () {
    var iframes = []

    window.addEventListener('message', function (e) {
      var data = e.data || {}

      if (data.type !== 'setHeightPleromaEmbed' || !validId(data.id)) {
        return
      }

      var iframe = iframes[data.id]

      if (!iframe || e.source !== iframe.contentWindow || !validHeight(data.height)) {
        return
      }

      iframe.height = String(Math.ceil(data.height))
    });

    [].forEach.call(document.querySelectorAll('iframe.pleroma-embed'), function (iframe) {
      iframe.scrolling = 'no'
      iframe.style.overflow = 'hidden'

      iframes.push(iframe)

      var id = iframes.length - 1

      var sendHeightRequest = function () {
        iframe.contentWindow.postMessage({
          type: 'setHeightPleromaEmbed',
          id: id
        }, '*')
      }

      iframe.addEventListener('load', sendHeightRequest)
      sendHeightRequest()
    })
  })
})()
/* end of embed.js */
