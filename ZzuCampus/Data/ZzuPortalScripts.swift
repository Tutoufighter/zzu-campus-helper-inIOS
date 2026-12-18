import Foundation

enum ZzuPortalScripts {
    /// 注入在 WKWebView documentStart 阶段的被动嗅探脚本（含动态 iframe 监听）
    static let networkSnifferJS: String = #"""
    (function() {
      function installOn(win) {
        try {
          if (!win) return;
          var root = win;
          try { if (win.top && win.top.document) root = win.top; } catch (e) {}
          if (!root.__ZZU_CAPTURED_COURSE_PAYLOADS__) root.__ZZU_CAPTURED_COURSE_PAYLOADS__ = [];
          if (!root.__ZZU_CAPTURED_EXAM_PAYLOADS__) root.__ZZU_CAPTURED_EXAM_PAYLOADS__ = [];

          function maybeSave(url, text) {
            if (!text || typeof text !== 'string' || text.length < 20) return;
            var u = String(url || '');
            var looksLikeCourse = text.indexOf('studentTableVms') !== -1 ||
              text.indexOf('courseTableVms') !== -1 ||
              (text.indexOf('"scheduleList"') !== -1 && text.indexOf('"lessonList"') !== -1) ||
              (text.indexOf('"activities"') !== -1 && (text.indexOf('"weekday"') !== -1 || text.indexOf('"startUnit"') !== -1 || text.indexOf('"startTime"') !== -1)) ||
              (u && (u.indexOf('course-table/get-data') !== -1 || u.indexOf('schedule-table/datum') !== -1 || u.indexOf('schedule-table/get-data') !== -1 || u.indexOf('print-data') !== -1));
            if (looksLikeCourse) {
              try {
                var parsed = JSON.parse(text);
                root.__ZZU_CAPTURED_COURSE_PAYLOADS__.push({ url: u, data: parsed });
                if (root.__ZZU_CAPTURED_COURSE_PAYLOADS__.length > 16) {
                  root.__ZZU_CAPTURED_COURSE_PAYLOADS__.shift();
                }
              } catch (e) {}
            }
            var looksLikeExam =
              text.indexOf('"examTime"') !== -1 ||
              text.indexOf('"examDate"') !== -1 ||
              text.indexOf('"examRoom"') !== -1 ||
              text.indexOf('"examPlace"') !== -1 ||
              text.indexOf('"seatNo"') !== -1 ||
              text.indexOf('"examTake') !== -1 ||
              text.indexOf('"dateTimePlace"') !== -1 ||
              text.indexOf('"examBatch"') !== -1 ||
              (u && (u.indexOf('exam-arrange') !== -1 || u.indexOf('exam-batch') !== -1 || u.indexOf('exam-info') !== -1 || u.indexOf('examInfo') !== -1 || u.indexOf('examTake') !== -1 || u.indexOf('stdExam') !== -1 || u.indexOf('my-exam') !== -1 || u.indexOf('exam-schedule') !== -1 || u.indexOf('getExam') !== -1));
            if (looksLikeExam) {
              try {
                var parsedExam = JSON.parse(text);
                root.__ZZU_CAPTURED_EXAM_PAYLOADS__.push({ url: u, data: parsedExam });
                if (root.__ZZU_CAPTURED_EXAM_PAYLOADS__.length > 16) {
                  root.__ZZU_CAPTURED_EXAM_PAYLOADS__.shift();
                }
              } catch (e) {}
            }
          }

          function maybeSaveObj(url, obj) {
            if (!obj || typeof obj !== 'object') return;
            try {
              var u = String(url || '');
              var hasKey = !!(obj.studentTableVms || obj.courseTableVms || obj.activities ||
                (obj.result && (obj.result.scheduleList || obj.result.studentTableVms || obj.result.activities)) ||
                (obj.data && (obj.data.scheduleList || obj.data.studentTableVms || obj.data.activities)));
              var urlHit = u && (u.indexOf('course-table/get-data') !== -1 || u.indexOf('schedule-table/datum') !== -1 || u.indexOf('schedule-table/get-data') !== -1 || u.indexOf('print-data') !== -1);
              if (hasKey || urlHit) {
                root.__ZZU_CAPTURED_COURSE_PAYLOADS__.push({ url: u, data: obj });
                if (root.__ZZU_CAPTURED_COURSE_PAYLOADS__.length > 16) {
                  root.__ZZU_CAPTURED_COURSE_PAYLOADS__.shift();
                }
              }
              var examUrlHit = u && (u.indexOf('exam-arrange') !== -1 || u.indexOf('exam-batch') !== -1 || u.indexOf('exam-info') !== -1 || u.indexOf('examInfo') !== -1 || u.indexOf('examTake') !== -1 || u.indexOf('stdExam') !== -1 || u.indexOf('my-exam') !== -1 || u.indexOf('exam-schedule') !== -1 || u.indexOf('getExam') !== -1);
              if (examUrlHit) {
                root.__ZZU_CAPTURED_EXAM_PAYLOADS__.push({ url: u, data: obj });
                if (root.__ZZU_CAPTURED_EXAM_PAYLOADS__.length > 16) {
                  root.__ZZU_CAPTURED_EXAM_PAYLOADS__.shift();
                }
              }
            } catch (e) {}
          }

          if (!win.__ZZU_XHR_HOOKED__) {
            win.__ZZU_XHR_HOOKED__ = true;

            if (win.XMLHttpRequest && win.XMLHttpRequest.prototype) {
              var origOpen = win.XMLHttpRequest.prototype.open;
              var origSend = win.XMLHttpRequest.prototype.send;
              win.XMLHttpRequest.prototype.open = function(method, url) {
                this.__zzu_url = url;
                return origOpen.apply(this, arguments);
              };
              win.XMLHttpRequest.prototype.send = function() {
                this.addEventListener('load', function() {
                  try {
                    if (this.status >= 200 && this.status < 300) {
                      var rt = this.responseType;
                      if (!rt || rt === 'text') {
                        if (typeof this.responseText === 'string') maybeSave(this.__zzu_url, this.responseText);
                      } else if (rt === 'json' && this.response) {
                        maybeSaveObj(this.__zzu_url, this.response);
                      }
                    }
                  } catch (e) {}
                });
                return origSend.apply(this, arguments);
              };
            }

            if (typeof win.fetch === 'function') {
              var origFetch = win.fetch;
              win.fetch = function(input, init) {
                var reqUrl = typeof input === 'string' ? input : (input && input.url ? input.url : '');
                return origFetch.apply(this, arguments).then(function(resp) {
                  try {
                    if (resp && resp.ok && resp.type !== 'opaque') {
                      var ct = (resp.headers && resp.headers.get) ? String(resp.headers.get('content-type') || '') : '';
                      if (ct.indexOf('json') !== -1 || ct.indexOf('text/plain') !== -1 ||
                          (reqUrl && (reqUrl.indexOf('course-table') !== -1 || reqUrl.indexOf('schedule-table') !== -1 || reqUrl.indexOf('exam') !== -1))) {
                        resp.clone().text().then(function(txt) { maybeSave(reqUrl, txt); }).catch(function(){});
                      }
                    }
                  } catch (e) {}
                  return resp;
                });
              };
            }
          }

          function hookIframes(doc) {
            if (!doc || !doc.querySelectorAll) return;
            var iframes = doc.querySelectorAll('iframe');
            for (var k = 0; k < iframes.length; k++) {
              var ifr = iframes[k];
              if (!ifr.__zzu_load_hooked__) {
                ifr.__zzu_load_hooked__ = true;
                ifr.addEventListener('load', function() {
                  try { installOn(this.contentWindow); } catch (e) {}
                });
              }
              try { if (ifr.contentWindow) installOn(ifr.contentWindow); } catch (e) {}
            }
          }

          function attachObserver() {
            if (win.__ZZU_MO_HOOKED__ || !win.MutationObserver || !win.document || !win.document.documentElement) return;
            win.__ZZU_MO_HOOKED__ = true;
            var timer = null;
            var mo = new win.MutationObserver(function(mutations) {
              var hasAdd = false;
              for (var mi = 0; mi < mutations.length; mi++) {
                if (mutations[mi].addedNodes && mutations[mi].addedNodes.length > 0) { hasAdd = true; break; }
              }
              if (!hasAdd || timer) return;
              timer = win.setTimeout(function() {
                timer = null;
                try { hookIframes(win.document); } catch (e) {}
              }, 250);
            });
            mo.observe(win.document.documentElement, { childList: true, subtree: true });
            hookIframes(win.document);
          }

          if (win.document && win.document.documentElement) {
            attachObserver();
          } else if (win.document && !win.__ZZU_DCL_HOOKED__) {
            win.__ZZU_DCL_HOOKED__ = true;
            win.document.addEventListener('DOMContentLoaded', function() {
              try { attachObserver(); } catch (e) {}
            }, { once: true });
          }

          hookIframes(win.document);
        } catch (e) {}
      }
      installOn(window);
    })();
    """#

    /// 页面诊断脚本：查看当前页标题、已拦截 JSON 数量、表格与 iframe 数量
    static let diagnoseJS: String = #"""
    (function() {
      var bodyLen = document.body ? (document.body.innerText || '').trim().length : 0;
      var tables = document.querySelectorAll('table').length;
      var frames = document.querySelectorAll('iframe').length;
      var payloads = [];
      var examPayloads = [];
      try {
        payloads = (window.top && window.top.__ZZU_CAPTURED_COURSE_PAYLOADS__) ? window.top.__ZZU_CAPTURED_COURSE_PAYLOADS__ : [];
        examPayloads = (window.top && window.top.__ZZU_CAPTURED_EXAM_PAYLOADS__) ? window.top.__ZZU_CAPTURED_EXAM_PAYLOADS__ : [];
      } catch (e) {
        payloads = window.__ZZU_CAPTURED_COURSE_PAYLOADS__ || [];
        examPayloads = window.__ZZU_CAPTURED_EXAM_PAYLOADS__ || [];
      }
      var urls = payloads.slice(-3).map(function(p) {
        return String(p.url || '').split('?')[0].split('/').slice(-2).join('/');
      }).join(', ');
      return '标题:' + (document.title || '无') +
        ' | 课表JSON:' + payloads.length + (urls ? ' (' + urls + ')' : '') +
        ' | 考试JSON:' + examPayloads.length +
        ' | 表格:' + tables +
        ' | iframe:' + frames +
        ' | 字数:' + bodyLen;
    })();
    """#

    /// 郑州大学新版教务课表高精度提取脚本（官方 JSON 优先 + 2D 占位矩阵无损补全）
    static let courseExtractJS: String = #"""
    (function() {
      function collectFrames(win, docs, wins) {
        try {
          if (!win || !win.document) return;
          docs.push(win.document);
          wins.push(win);
          var frames = win.frames || [];
          for (var i = 0; i < frames.length; i++) {
            collectFrames(frames[i], docs, wins);
          }
        } catch (e) {}
      }

      function findSemesterStartDate(docs) {
        for (var i = 0; i < docs.length; i++) {
          var txt = (docs[i].body && docs[i].body.innerText) ? docs[i].body.innerText : '';
          var m = txt.match(/学期起始日期[:：]?\s*(\d{4}-\d{2}-\d{2})/);
          if (m) return m[1];
        }
        return '';
      }

      function parseWeeksExpr(expr) {
        var raw = String(expr || '').trim();
        var clean = raw
          .replace(/（/g, '(').replace(/）/g, ')')
          .replace(/[～~—–至到]/g, '-')
          .replace(/[，、；;]/g, ',')
          .replace(/第/g, '')
          .replace(/\s+/g, '');
        if (!clean) {
          return { startWeek: 1, endWeek: 18, weekParity: 0, weeksLabel: '', activeWeeks: [] };
        }
        var seen = {};
        var weeks = [];
        var segs = clean.split(',');
        for (var i = 0; i < segs.length; i++) {
          var seg = segs[i].trim();
          if (!seg) continue;
          var segParity = 0;
          if (seg.indexOf('单') !== -1) segParity = 1;
          else if (seg.indexOf('双') !== -1) segParity = 2;
          var stripped = seg.replace(/[单双周()]/g, '');
          var rm = stripped.match(/(\d{1,2})-(\d{1,2})/);
          if (rm) {
            var a = Math.max(1, Math.min(25, parseInt(rm[1], 10)));
            var b = Math.max(1, Math.min(25, parseInt(rm[2], 10)));
            var lo = Math.min(a, b), hi = Math.max(a, b);
            for (var w = lo; w <= hi; w++) {
              if (segParity === 1 && w % 2 !== 1) continue;
              if (segParity === 2 && w % 2 !== 0) continue;
              if (!seen[w]) { seen[w] = true; weeks.push(w); }
            }
          } else {
            var nums = stripped.match(/\d{1,2}/g) || [];
            for (var k = 0; k < nums.length; k++) {
              var n = parseInt(nums[k], 10);
              if (n >= 1 && n <= 25 && !seen[n]) { seen[n] = true; weeks.push(n); }
            }
          }
        }
        weeks.sort(function(x, y) { return x - y; });
        var sw = weeks.length ? weeks[0] : 1;
        var ew = weeks.length ? weeks[weeks.length - 1] : 18;
        var parity = 0;
        if (weeks.length >= 2) {
          var allOdd = weeks.every(function(n){ return n % 2 === 1; });
          var allEven = weeks.every(function(n){ return n % 2 === 0; });
          if (allOdd) parity = 1;
          else if (allEven) parity = 2;
        }
        return { startWeek: sw, endWeek: ew, weekParity: parity, weeksLabel: raw.replace(/\s+/g, ''), activeWeeks: weeks };
      }

      function parseWeeksBitmask(mask) {
        if (typeof mask !== 'string' || !/^[01]{8,}$/.test(mask)) return [];
        var out = [];
        for (var i = 1; i < mask.length && i <= 25; i++) {
          if (mask.charAt(i) === '1') out.push(i);
        }
        return out;
      }

      function formatWeeksLabelFromArray(arr) {
        if (!arr || !arr.length) return '';
        if (arr.length === 1) return arr[0] + '周';
        var allOdd = arr.length >= 3 && arr.every(function(n){ return n % 2 === 1; });
        var step2 = true;
        for (var i = 1; i < arr.length; i++) {
          if (arr[i] - arr[i - 1] !== 2) { step2 = false; break; }
        }
        if (allOdd && step2) return arr[0] + '-' + arr[arr.length - 1] + '(单)周';
        var allEven = arr.length >= 3 && arr.every(function(n){ return n % 2 === 0; });
        if (allEven && step2) return arr[0] + '-' + arr[arr.length - 1] + '(双)周';
        var parts = [], rs = arr[0], prev = arr[0];
        for (var j = 1; j < arr.length; j++) {
          if (arr[j] === prev + 1) { prev = arr[j]; }
          else { parts.push(rs === prev ? String(rs) : (rs + '-' + prev)); rs = prev = arr[j]; }
        }
        parts.push(rs === prev ? String(rs) : (rs + '-' + prev));
        return parts.join(',') + '周';
      }

      function timeToPeriod(val, isEnd) {
        if (val === null || val === undefined || val === '') return 0;
        var hhmm = typeof val === 'number' ? val : (parseInt(String(val).replace(':', '').trim(), 10) || 0);
        if (hhmm < 700) return 0;
        var starts = [800, 900, 1010, 1110, 1400, 1500, 1610, 1710, 1900, 2000];
        var ends   = [850, 950, 1100, 1200, 1450, 1550, 1700, 1800, 1950, 2050];
        var ref = isEnd ? ends : starts;
        var best = 1, bestDiff = 9999;
        for (var i = 0; i < ref.length; i++) {
          var d = Math.abs(hhmm - ref[i]);
          if (d < bestDiff) { bestDiff = d; best = i + 1; }
        }
        return bestDiff <= 45 ? best : 0;
      }

      function extractName(v) {
        if (!v) return '';
        if (typeof v === 'string') return v.trim();
        if (typeof v === 'object') return String(v.nameZh || v.name || v.title || v.roomName || v.text || '').trim();
        return '';
      }

      function extractTeachers(a) {
        if (Array.isArray(a.teachers)) return a.teachers.map(extractName).filter(Boolean).join(',');
        if (Array.isArray(a.teacherNames)) return a.teacherNames.filter(Boolean).join(',');
        if (Array.isArray(a.teacherAssignmentList)) {
          return a.teacherAssignmentList.map(function(t){ return extractName(t && (t.person || t.teacher || t)); }).filter(Boolean).join(',');
        }
        return extractName(a.teacher || a.teacherName || a.personName);
      }

      function extractWeekIndexes(a) {
        var raw = a.weekIndexes;
        var list = [];
        if (Array.isArray(raw)) { list = raw.map(Number); }
        else if (typeof raw === 'string' && raw.trim()) { list = (raw.match(/\d{1,2}/g) || []).map(Number); }
        else if (a.weekIndex !== undefined && a.weekIndex !== null) {
          var single = parseInt(a.weekIndex, 10);
          if (!isNaN(single)) list = [single];
        }
        var seen = {}, clean = [];
        for (var i = 0; i < list.length; i++) {
          var n = list[i];
          if (n >= 1 && n <= 25 && !seen[n]) { seen[n] = true; clean.push(n); }
        }
        clean.sort(function(x, y){ return x - y; });
        return clean;
      }

      function normalizeActivities(acts) {
        var out = [];
        if (!Array.isArray(acts)) return out;
        for (var i = 0; i < acts.length; i++) {
          var a = acts[i];
          if (!a || typeof a !== 'object') continue;
          var name = extractName(a.courseName || a.course || a.lessonName || a.name).trim();
          var expName = extractName(a.experiment || a.itemName || a.experimentName);
          if (!name && expName) name = expName;
          if (!name) continue;
          var weekday = parseInt(a.weekday || a.dayOfWeek || a.weekDay || 0, 10);
          if (!(weekday >= 1 && weekday <= 7)) continue;

          var startP = parseInt(a.startUnit || a.startSection || a.startPeriod || a.beginUnit || 0, 10);
          var endP = parseInt(a.endUnit || a.endSection || a.endPeriod || 0, 10);
          if (!(startP >= 1 && startP <= 12)) {
            var unitArr = Array.isArray(a.units) ? a.units : (Array.isArray(a.sections) ? a.sections : []);
            var validUnits = unitArr.map(Number).filter(function(u){ return u >= 1 && u <= 12; });
            if (validUnits.length) {
              startP = Math.min.apply(null, validUnits);
              endP = Math.max.apply(null, validUnits);
            } else {
              startP = timeToPeriod(a.startTime, false);
              endP = timeToPeriod(a.endTime, true) || startP;
            }
          }
          if (!(startP >= 1 && startP <= 12)) continue;
          if (!(endP >= startP && endP <= 12)) {
            var periodsCnt = parseInt(a.periods || 0, 10);
            endP = periodsCnt > 1 ? (startP + periodsCnt - 1) : startP;
          }
          startP = Math.min(10, Math.max(1, startP));
          endP = Math.min(10, Math.max(startP, endP));

          var wIdx = extractWeekIndexes(a);
          if (!wIdx.length) wIdx = parseWeeksBitmask(a.validWeeks || a.vaildWeeks || a.weeks);
          var wMeta = parseWeeksExpr(a.weeksStr || a.weekStr || (typeof a.weeks === 'string' && !/^[01]{8,}$/.test(a.weeks) ? a.weeks : ''));
          var activeWeeks = wIdx.length ? wIdx : wMeta.activeWeeks;
          var sw = activeWeeks.length ? activeWeeks[0] : wMeta.startWeek;
          var ew = activeWeeks.length ? activeWeeks[activeWeeks.length - 1] : wMeta.endWeek;
          var parity = 0;
          if (activeWeeks.length >= 2) {
            if (activeWeeks.every(function(n){ return n % 2 === 1; })) parity = 1;
            else if (activeWeeks.every(function(n){ return n % 2 === 0; })) parity = 2;
          } else if (!activeWeeks.length) {
            parity = wMeta.weekParity;
          }

          var room = extractName(a.room || a.roomName || a.classroom || a.customPlace || a.roomText || a.place || a.address);
          if (!room && expName && expName !== name) room = expName;
          if (!room) room = '主校区教学楼';
          var building = extractName(a.building || a.campus);
          if (building && room.indexOf(building) === -1 && room !== '主校区教学楼' && !/^[东西南北物图体实]/.test(room)) {
            room = building + ' ' + room;
          }
          var credit = parseFloat(a.credits || a.credit || (a.course && a.course.credits) || 3.0) || 3.0;
          var weeksLbl = wMeta.weeksLabel || formatWeeksLabelFromArray(activeWeeks) || (sw === ew ? (sw + '周') : (sw + '-' + ew + '周'));

          out.push({
            name: name, location: room, teacher: extractTeachers(a),
            dayOfWeek: weekday, startPeriod: startP, endPeriod: endP,
            startWeek: sw, endWeek: ew, weekParity: parity,
            weeksLabel: weeksLbl, activeWeeks: activeWeeks, credit: credit
          });
        }
        return out;
      }

      function extractFromScheduleDatum(obj) {
        if (!obj || typeof obj !== 'object') return [];
        if (!Array.isArray(obj.scheduleList) || obj.scheduleList.length === 0) return [];
        var lessonMap = {};
        if (Array.isArray(obj.lessonList)) {
          for (var li = 0; li < obj.lessonList.length; li++) {
            var l = obj.lessonList[li];
            if (l && l.id !== undefined && l.id !== null) lessonMap[String(l.id)] = l;
          }
        }
        var grouped = {}, order = [];
        for (var i = 0; i < obj.scheduleList.length; i++) {
          var s = obj.scheduleList[i];
          if (!s || typeof s !== 'object') continue;
          var lesson = (s.lessonId !== undefined && s.lessonId !== null) ? lessonMap[String(s.lessonId)] : null;
          var name = extractName(s.courseName || (lesson && (lesson.courseName || lesson.course || lesson.name)) || s.lessonName || s.name).trim();
          if (!name) continue;
          var weekday = parseInt(s.weekday || s.dayOfWeek || 0, 10);
          if (!(weekday >= 1 && weekday <= 7)) continue;
          var startP = parseInt(s.startUnit || s.startPeriod || s.startSection || 0, 10) || timeToPeriod(s.startTime, false);
          var endP = parseInt(s.endUnit || s.endPeriod || s.endSection || 0, 10) || timeToPeriod(s.endTime, true);
          if (!(startP >= 1 && startP <= 12)) continue;
          if (!(endP >= startP && endP <= 12)) {
            var pCnt = parseInt(s.periods || 0, 10);
            endP = pCnt > 1 ? (startP + pCnt - 1) : startP;
          }
          startP = Math.min(10, Math.max(1, startP));
          endP = Math.min(10, Math.max(startP, endP));

          var room = extractName(s.room || s.roomName || s.customPlace || s.place) || '主校区教学楼';
          var teacher = extractTeachers(s) || (lesson ? extractTeachers(lesson) : '');
          var credit = parseFloat((lesson && (lesson.credits || lesson.credit || (lesson.course && lesson.course.credits))) || s.credits || 3.0) || 3.0;
          var wArr = extractWeekIndexes(s);
          if (!wArr.length && s.weeksStr) wArr = parseWeeksExpr(s.weeksStr).activeWeeks;

          var key = name + '|' + weekday + '|' + startP + '|' + endP + '|' + room + '|' + teacher;
          if (!grouped[key]) {
            grouped[key] = { name: name, location: room, teacher: teacher, dayOfWeek: weekday, startPeriod: startP, endPeriod: endP, credit: credit, weeksMap: {} };
            order.push(key);
          }
          for (var wi = 0; wi < wArr.length; wi++) grouped[key].weeksMap[wArr[wi]] = true;
        }
        var out = [];
        for (var oi = 0; oi < order.length; oi++) {
          var g = grouped[order[oi]];
          var weeks = Object.keys(g.weeksMap).map(Number).filter(function(n){ return n >= 1 && n <= 25; }).sort(function(a, b){ return a - b; });
          var sw = weeks.length ? weeks[0] : 1;
          var ew = weeks.length ? weeks[weeks.length - 1] : 18;
          var parity = 0;
          if (weeks.length >= 2) {
            if (weeks.every(function(n){ return n % 2 === 1; })) parity = 1;
            else if (weeks.every(function(n){ return n % 2 === 0; })) parity = 2;
          }
          out.push({
            name: g.name, location: g.location, teacher: g.teacher,
            dayOfWeek: g.dayOfWeek, startPeriod: g.startPeriod, endPeriod: g.endPeriod,
            startWeek: sw, endWeek: ew, weekParity: parity,
            weeksLabel: formatWeeksLabelFromArray(weeks), activeWeeks: weeks, credit: g.credit
          });
        }
        return out;
      }

      function extractFromAnyJsonObject(obj) {
        if (!obj || typeof obj !== 'object') return [];
        var out = [];
        var datumItems = extractFromScheduleDatum(obj);
        if (datumItems.length > 0) out = out.concat(datumItems);

        if (Array.isArray(obj.studentTableVms)) {
          for (var i = 0; i < obj.studentTableVms.length; i++) {
            var vm = obj.studentTableVms[i];
            if (!vm) continue;
            var acts = normalizeActivities(vm.activities);
            if (acts.length > 0) out = out.concat(acts);
            else if (Array.isArray(vm.arrangeInfo)) out = out.concat(normalizeActivities(vm.arrangeInfo));
            if (Array.isArray(vm.virtualActivities)) out = out.concat(normalizeActivities(vm.virtualActivities));
            if (Array.isArray(vm.experimentActivities)) out = out.concat(normalizeActivities(vm.experimentActivities));
          }
        }
        if (Array.isArray(obj.courseTableVms)) {
          for (var ci = 0; ci < obj.courseTableVms.length; ci++) {
            var cvm = obj.courseTableVms[ci];
            if (cvm) out = out.concat(normalizeActivities(cvm.activities));
          }
        }
        if (obj.studentTableVm && obj.studentTableVm.activities) out = out.concat(normalizeActivities(obj.studentTableVm.activities));
        if (Array.isArray(obj.activities)) out = out.concat(normalizeActivities(obj.activities));
        if (obj.result && typeof obj.result === 'object') out = out.concat(extractFromAnyJsonObject(obj.result));
        if (obj.data && typeof obj.data === 'object') out = out.concat(extractFromAnyJsonObject(obj.data));
        return out;
      }

      function weekdayFromHeaderText(text) {
        var t = (text || '').replace(/\s+/g, '');
        if (t.indexOf('星期一') !== -1 || t.indexOf('周一') !== -1) return 1;
        if (t.indexOf('星期二') !== -1 || t.indexOf('周二') !== -1) return 2;
        if (t.indexOf('星期三') !== -1 || t.indexOf('周三') !== -1) return 3;
        if (t.indexOf('星期四') !== -1 || t.indexOf('周四') !== -1) return 4;
        if (t.indexOf('星期五') !== -1 || t.indexOf('周五') !== -1) return 5;
        if (t.indexOf('星期六') !== -1 || t.indexOf('周六') !== -1) return 6;
        if (t.indexOf('星期日') !== -1 || t.indexOf('星期天') !== -1 || t.indexOf('周日') !== -1 || t.indexOf('周天') !== -1) return 7;
        return 0;
      }

      function splitZzuTail(rawTail) {
        var tail = (rawTail || '')
          .replace(/人数\s*[:：]\s*\d+\s*\/\s*\d+.*$/g, '')
          .replace(/[\r\n]+/g, ' ')
          .replace(/\s+/g, ' ')
          .trim();
        if (!tail) return { location: '主校区教学楼', teacher: '' };
        if (tail.charAt(0) === '&' || tail.indexOf('& ') === 0) {
          var expLoc = tail.replace(/^&\s*/, '').trim();
          return { location: expLoc || '物理/专业实验室', teacher: '' };
        }
        var tokens = tail.split(/\s+/).filter(Boolean);
        var teacher = '';
        if (tokens.length >= 2) {
          var last = tokens[tokens.length - 1];
          if (/^[\u4e00-\u9fa5·]{2,4}$/.test(last) && !/(校区|教学楼|体育馆|操场|实验室|中心|全校)/.test(last)) {
            teacher = last;
            tokens.pop();
          }
        }
        if (tokens.length >= 2 && /^(主校区|南校区|北校区|东校区)$/.test(tokens[0])) {
          tokens.shift();
        }
        var location = tokens.join(' ').trim() || '主校区教学楼';
        return { location: location, teacher: teacher };
      }

      function isClassRosterLine(s) {
        if (!s) return false;
        return /^全校$|人数\s*[:：]|\d{2,4}级|级\d*班|;\s*|；\s*|卓越工程师|\d+班$|实验班$|全校公选/.test(s);
      }

      function parseZzuCellText(cellText, day, fallbackStartP, fallbackEndP) {
        var out = [];
        var normalized = String(cellText || '')
          .replace(/\r\n/g, '\n')
          .replace(/（/g, '(').replace(/）/g, ')')
          .replace(/周\)\s*\n\s*\(/g, '周)(')
          .replace(/-\s*\n\s*(\d+节\))/g, '-$1')
          .replace(/(\d+)\s*-\s*\n\s*(\d+)/g, '$1-$2')
          .replace(/([^\n])\s+((?:#\d+\s*)?\((?:[^()]+|\([^()]*\))*周(?:\([单双]\)|[单双])?\)\s*\(第?\d{1,2}(?:\s*[-~,，]\s*\d{1,2})*节\))/g, '$1\n$2');

        var lines = normalized.split('\n').map(function(l){ return l.trim(); }).filter(Boolean);
        if (lines.length === 0) return out;

        var anchorRe = /(?:#\d+\s*)?\(((?:[^()]+|\([^()]*\))*周(?:\([单双]\)|[单双])?)\)\s*\(第?(\d{1,2})(?:\s*[-~,，]\s*(\d{1,2}))*节\)\s*(.*)/;
        var codeRe = /^\(?\d{4,}[-_]\d+\)?$/;

        var merged = [];
        for (var i = 0; i < lines.length; i++) {
          var line = lines[i];
          if (merged.length > 0 && /^第?\d{1,2}(?:[-~,，]\d{1,2})*节\)/.test(line)) merged[merged.length - 1] += line;
          else if (merged.length > 0 && /^\(?[ⅠⅡⅢⅣI1-4]+\)$/.test(line)) merged[merged.length - 1] += line;
          else if (merged.length > 0 && /^\)$/.test(line)) merged[merged.length - 1] += line;
          else if (merged.length > 0 && /周\)\s*\(第?\d{1,2}(?:\s*[-~,，]\s*\d{1,2})*节\)\s*$/.test(merged[merged.length - 1]) && !isClassRosterLine(line) && !anchorRe.test(line) && !codeRe.test(line)) merged[merged.length - 1] += ' ' + line;
          else merged.push(line);
        }

        for (var mIdx = 0; mIdx < merged.length - 1; mIdx++) {
          var curAm = merged[mIdx].match(anchorRe);
          if (!curAm) continue;
          var curTail = (curAm[4] || '').trim();
          var nextL = merged[mIdx + 1];
          var afterNext = merged[mIdx + 2] || '';
          var nextLooksLikeNewCourse = codeRe.test(afterNext) || anchorRe.test(afterNext);
          if (!nextL || nextLooksLikeNewCourse || anchorRe.test(nextL) || codeRe.test(nextL)) continue;
          var isWrappedFragment =
            /^[\u4e00-\u9fa5]$/.test(nextL) ||
            /^\d{1,3}\s+[\u4e00-\u9fa5·]{2,4}$/.test(nextL) ||
            /^[馆楼室场]\s+[\u4e00-\u9fa5·]{2,4}$/.test(nextL) ||
            /^\d{1,3}\)(?:\s*人数.*)?$/.test(nextL);
          var tailIncomplete = curTail === '' || /[-_]$/.test(curTail) || /^(主校区|南校区|北校区|东校区)$/.test(curTail);
          if (isWrappedFragment) {
            merged[mIdx] = merged[mIdx] + nextL;
            merged.splice(mIdx + 1, 1);
            mIdx--;
          } else if (tailIncomplete && !isClassRosterLine(nextL) && nextL.length <= 20) {
            merged[mIdx] = merged[mIdx] + ' ' + nextL;
            merged.splice(mIdx + 1, 1);
            mIdx--;
          }
        }

        var lastCourseName = '';
        for (var idx = 0; idx < merged.length; idx++) {
          var am = merged[idx].match(anchorRe);
          if (!am) {
            if (isClassRosterLine(merged[idx])) lastCourseName = '';
            continue;
          }
          var wMeta = parseWeeksExpr(am[1]);
          var startP = Math.min(10, Math.max(1, parseInt(am[2], 10) || fallbackStartP));
          var endP = Math.min(10, Math.max(startP, parseInt(am[3], 10) || startP));
          var tailInfo = splitZzuTail(am[4]);

          var titleParts = [];
          var hitPrevAnchor = false;
          for (var b = idx - 1; b >= Math.max(0, idx - 5); b--) {
            var cand = merged[b];
            if (codeRe.test(cand)) continue;
            if (anchorRe.test(cand)) { hitPrevAnchor = true; break; }
            if (isClassRosterLine(cand)) break;
            if (cand.length >= 2) {
              titleParts.unshift(cand.replace(/^[★※•·\s]+/, '').replace(/\s+\d{5,}.*$/, '').trim());
              if (titleParts.length >= 2 || cand.indexOf('《') !== -1 || titleParts[0].length >= 4) {
                if (b > 0 && !codeRe.test(merged[b - 1]) && !anchorRe.test(merged[b - 1]) && !isClassRosterLine(merged[b - 1]) &&
                    (cand.indexOf('》') !== -1 || /^\(?[ⅠⅡⅢⅣI1-4]/.test(cand) || merged[b - 1].indexOf('《') !== -1)) {
                  continue;
                }
                break;
              }
            }
          }
          var courseName = titleParts.join('').trim();
          if (!courseName && hitPrevAnchor && lastCourseName) courseName = lastCourseName;
          if (!courseName) continue;
          lastCourseName = courseName;

          out.push({
            name: courseName, location: tailInfo.location, teacher: tailInfo.teacher,
            dayOfWeek: day, startPeriod: startP, endPeriod: endP,
            startWeek: wMeta.startWeek, endWeek: wMeta.endWeek, weekParity: wMeta.weekParity,
            weeksLabel: wMeta.weeksLabel, activeWeeks: wMeta.activeWeeks, credit: 3.0
          });
        }
        return out;
      }

      function directRowsOfTable(table) {
        var rows = [];
        var children = table.children || [];
        for (var i = 0; i < children.length; i++) {
          var tag = children[i].tagName;
          if (tag === 'TR') rows.push(children[i]);
          else if (tag === 'THEAD' || tag === 'TBODY' || tag === 'TFOOT') {
            var sub = children[i].children || [];
            for (var j = 0; j < sub.length; j++) if (sub[j].tagName === 'TR') rows.push(sub[j]);
          }
        }
        return rows.length ? rows : Array.prototype.slice.call(table.querySelectorAll('tr'));
      }

      function directCellsOfRow(row) {
        var cells = [], children = row.children || [];
        for (var i = 0; i < children.length; i++) {
          var tag = children[i].tagName;
          if (tag === 'TD' || tag === 'TH') cells.push(children[i]);
        }
        return cells;
      }

      function inferRowPeriod(positioned, fallbackPeriod) {
        for (var i = 0; i < Math.min(2, positioned.length); i++) {
          var t = (positioned[i].text || '').replace(/\s+/g, '');
          var m = t.match(/^第?(\d{1,2})节?$/);
          if (m) {
            var n = parseInt(m[1], 10);
            if (n >= 1 && n <= 10) return n;
          }
        }
        return fallbackPeriod;
      }

      function isElementVisible(el, doc) {
        try {
          if (!el) return false;
          var view = doc && doc.defaultView;
          if (view && typeof view.getComputedStyle === 'function') {
            var cur = el;
            while (cur && cur.nodeType === 1) {
              var cs = view.getComputedStyle(cur);
              if (cs && (cs.display === 'none' || cs.visibility === 'hidden')) return false;
              cur = cur.parentElement;
            }
          }
          if (el.style && (el.style.display === 'none' || el.style.visibility === 'hidden')) return false;
        } catch (e) {}
        return true;
      }

      function parseDomTablesWithMatrix(doc) {
        var found = [];
        var tables = doc.querySelectorAll('table');
        for (var t = 0; t < tables.length; t++) {
          var table = tables[t];
          if (!isElementVisible(table, doc)) continue;
          var txt = table.innerText || '';
          if (txt.indexOf('星期一') === -1 && txt.indexOf('周一') === -1) continue;
          var rows = directRowsOfTable(table);
          if (rows.length < 2) continue;

          var occupied = [];
          function isOcc(r, c) { return occupied[r] && occupied[r][c]; }
          function markOcc(r, c, rs, cs) {
            for (var dr = 0; dr < rs; dr++) {
              if (!occupied[r + dr]) occupied[r + dr] = {};
              for (var dc = 0; dc < cs; dc++) occupied[r + dr][c + dc] = true;
            }
          }

          var colToWeekday = {}, headerRowIdx = -1;
          for (var r = 0; r < rows.length; r++) {
            var cells = directCellsOfRow(rows[r]);
            var col = 0, rowWeekdayHits = 0, positioned = [];
            for (var ci = 0; ci < cells.length; ci++) {
              while (isOcc(r, col)) col++;
              var cell = cells[ci];
              var rs = Math.max(1, parseInt(cell.getAttribute('rowspan') || '1', 10) || 1);
              var cs = Math.max(1, parseInt(cell.getAttribute('colspan') || '1', 10) || 1);
              markOcc(r, col, rs, cs);
              var text = (cell.innerText || '').trim();
              positioned.push({ col: col, rs: rs, text: text });
              if (headerRowIdx === -1) {
                var wd = weekdayFromHeaderText(text);
                if (wd > 0) { colToWeekday[col] = wd; rowWeekdayHits++; }
              }
              col += cs;
            }
            if (headerRowIdx === -1 && rowWeekdayHits >= 5) { headerRowIdx = r; continue; }
            if (headerRowIdx === -1) continue;
            var startP = inferRowPeriod(positioned, Math.min(10, Math.max(1, r - headerRowIdx)));
            for (var j = 0; j < positioned.length; j++) {
              var item = positioned[j];
              var wd = colToWeekday[item.col];
              if (!wd || !item.text || item.text.length < 4) continue;
              var endP = Math.min(10, Math.max(startP, startP + item.rs - 1));
              found = found.concat(parseZzuCellText(item.text, wd, startP, endP));
            }
          }
        }
        return found;
      }

      function mergeJsonWithDomItems(jsonItems, domItems) {
        if (!domItems || domItems.length === 0) return jsonItems;
        if (!jsonItems || jsonItems.length === 0) return domItems;
        function normName(s) {
          return String(s || '').replace(/[《》()（）\s·•★※]/g, '').replace(/Ⅰ/g, 'I').replace(/Ⅱ/g, 'II').replace(/Ⅲ/g, 'III').replace(/Ⅳ/g, 'IV').toLowerCase();
        }
        function weeksOf(it) {
          if (Array.isArray(it.activeWeeks) && it.activeWeeks.length > 0) return it.activeWeeks.slice();
          var arr = [];
          for (var w = it.startWeek || 1; w <= (it.endWeek || 18); w++) {
            if (it.weekParity === 1 && w % 2 !== 1) continue;
            if (it.weekParity === 2 && w % 2 !== 0) continue;
            arr.push(w);
          }
          return arr;
        }
        function periodsOverlap(a, b) {
          return a.dayOfWeek === b.dayOfWeek && a.startPeriod <= b.endPeriod && b.startPeriod <= a.endPeriod;
        }
        function namesSimilar(a, b) {
          var na = normName(a), nb = normName(b);
          return !!na && !!nb && (na === nb || na.indexOf(nb) !== -1 || nb.indexOf(na) !== -1);
        }
        var result = [];
        for (var i = 0; i < jsonItems.length; i++) {
          var ji = jsonItems[i];
          var isGenericRoom = !ji.location || ji.location === '主校区教学楼' || /^(主校区|南校区|北校区|东校区)$/.test(ji.location);
          if (!isGenericRoom) { result.push(ji); continue; }
          var jWeeks = weeksOf(ji), jWeekSet = {};
          for (var jw = 0; jw < jWeeks.length; jw++) jWeekSet[jWeeks[jw]] = true;
          var matchedSpecific = [], coveredSet = {};
          for (var d = 0; d < domItems.length; d++) {
            var di = domItems[d];
            if (!di.location || di.location === '主校区教学楼') continue;
            if (!periodsOverlap(ji, di) || !namesSimilar(ji.name, di.name)) continue;
            var dWeeks = weeksOf(di).filter(function(w) { return !!jWeekSet[w] && !coveredSet[w]; });
            if (dWeeks.length === 0) continue;
            for (var dw = 0; dw < dWeeks.length; dw++) coveredSet[dWeeks[dw]] = true;
            matchedSpecific.push({
              name: ji.name, location: di.location, teacher: ji.teacher || di.teacher || '',
              dayOfWeek: ji.dayOfWeek, startPeriod: ji.startPeriod, endPeriod: ji.endPeriod,
              startWeek: dWeeks[0], endWeek: dWeeks[dWeeks.length - 1],
              weekParity: dWeeks.length >= 2 && dWeeks.every(function(n){ return n % 2 === 1; }) ? 1 : (dWeeks.length >= 2 && dWeeks.every(function(n){ return n % 2 === 0; }) ? 2 : 0),
              weeksLabel: formatWeeksLabelFromArray(dWeeks), activeWeeks: dWeeks, credit: ji.credit
            });
          }
          if (matchedSpecific.length === 0) {
            result.push(ji);
          } else {
            for (var ms = 0; ms < matchedSpecific.length; ms++) result.push(matchedSpecific[ms]);
            var remainingWeeks = jWeeks.filter(function(w) { return !coveredSet[w]; });
            if (remainingWeeks.length > 0) {
              result.push({
                name: ji.name, location: ji.location, teacher: ji.teacher,
                dayOfWeek: ji.dayOfWeek, startPeriod: ji.startPeriod, endPeriod: ji.endPeriod,
                startWeek: remainingWeeks[0], endWeek: remainingWeeks[remainingWeeks.length - 1],
                weekParity: remainingWeeks.length >= 2 && remainingWeeks.every(function(n){ return n % 2 === 1; }) ? 1 : (remainingWeeks.length >= 2 && remainingWeeks.every(function(n){ return n % 2 === 0; }) ? 2 : 0),
                weeksLabel: formatWeeksLabelFromArray(remainingWeeks), activeWeeks: remainingWeeks, credit: ji.credit
              });
            }
          }
        }
        return result;
      }

      var docs = [], wins = [];
      collectFrames(window, docs, wins);
      var semesterStartDate = findSemesterStartDate(docs);
      var domItems = [];
      for (var dm = 0; dm < docs.length; dm++) domItems = domItems.concat(parseDomTablesWithMatrix(docs[dm]));

      try {
        var root = window.top || window;
        var payloads = root.__ZZU_CAPTURED_COURSE_PAYLOADS__ || [];
        var bestItems = [], bestSource = '教务官方 JSON 接口（高精度）';
        var fallbackItems = [], fallbackSource = '教务官方 JSON 接口（高精度）';
        for (var p = payloads.length - 1; p >= 0; p--) {
          var payloadUrl = String(payloads[p].url || '');
          var extracted = extractFromAnyJsonObject(payloads[p].data);
          if (extracted.length === 0) continue;
          var isDatum = payloadUrl.indexOf('schedule-table/datum') !== -1 ||
            (payloads[p].data && payloads[p].data.result && Array.isArray(payloads[p].data.result.scheduleList));
          var isTableApi = isDatum ||
            payloadUrl.indexOf('course-table/get-data') !== -1 ||
            !!(payloads[p].data && (payloads[p].data.studentTableVms || (payloads[p].data.result && payloads[p].data.result.studentTableVms)));
          var srcLabel = isDatum ? '教务官方实时排课接口（含调停课）' : '教务官方 JSON 接口（高精度）';
          if (isTableApi && extracted.length >= 3) { bestItems = extracted; bestSource = srcLabel; break; }
          if (extracted.length > fallbackItems.length) { fallbackItems = extracted; fallbackSource = srcLabel; }
        }
        if (bestItems.length === 0 && fallbackItems.length > 0) { bestItems = fallbackItems; bestSource = fallbackSource; }
        if (bestItems.length > 0) {
          return JSON.stringify({ source: bestSource, semesterStartDate: semesterStartDate, items: mergeJsonWithDomItems(bestItems, domItems) });
        }
      } catch (e) {}

      for (var w = 0; w < wins.length; w++) {
        try {
          var fromWin = extractFromAnyJsonObject(wins[w]);
          if (fromWin.length > 0) {
            return JSON.stringify({ source: '教务页面数据模型（高精度）', semesterStartDate: semesterStartDate, items: mergeJsonWithDomItems(fromWin, domItems) });
          }
        } catch (e) {}
      }

      return JSON.stringify({ source: '郑大新版课表精准解析', semesterStartDate: semesterStartDate, items: domItems });
    })();
    """#

    /// 郑州大学教务成绩单高精度提取脚本（自动识别公选不计绩点 + 修正不及格误判）
    static let gradeExtractJS: String = #"""
    (function() {
      var results = [];
      function collectDocs(win, out) {
        try {
          if (!win || !win.document) return;
          out.push(win.document);
          var frames = win.frames || [];
          for (var i = 0; i < frames.length; i++) collectDocs(frames[i], out);
        } catch (e) {}
      }

      function toNumericScore(raw, isFallbackScan) {
        var s = (raw || '').replace(/\s+/g, '').trim();
        if (!s) return null;
        var upper = s.toUpperCase();
        if (s.indexOf('不及格') !== -1 || s.indexOf('不合格') !== -1 || s.indexOf('不通过') !== -1 ||
            s.indexOf('缺考') !== -1 || s.indexOf('作弊') !== -1 || upper === 'E' || upper === 'F') {
          return 0;
        }
        if (s === '优' || s.indexOf('优秀') !== -1 || upper === 'A' || upper === 'A+' || upper === 'A-') return 95;
        if (s === '良' || s.indexOf('良好') !== -1 || upper === 'B' || upper === 'B+' || upper === 'B-') return 85;
        if (s.indexOf('通过') !== -1 || upper === 'P' || upper === 'PASS' || upper === 'PASSED') return 80;
        if (s === '中' || s.indexOf('中等') !== -1 || upper === 'C' || upper === 'C+' || upper === 'C-') return 75;
        if (s.indexOf('及格') !== -1 || s.indexOf('合格') !== -1 || upper === 'D') return 65;
        if (/^\d{1,3}(?:\.\d+)?$/.test(s)) {
          var num = parseFloat(s);
          if (!isNaN(num) && num >= 0 && num <= 100) {
            if (isFallbackScan && num > 0 && num <= 5.0 && s.indexOf('.') !== -1) return null;
            return Math.round(num);
          }
        }
        return null;
      }

      var seen = {};
      function isElectiveNoGpaText(txt) {
        return /(公选|公共选修|任选|任意选修|通识选修|校级选修|全校选修|不计绩点|无绩点)/.test(txt || '');
      }

      function parseOfficialGpaCell(raw) {
        var s = (raw || '').replace(/\s+/g, '').trim();
        if (!s || s === '-' || s === '--' || s === '/' || s === '无' || s.indexOf('不计') !== -1 || s.toUpperCase() === 'N/A') {
          return { present: false, value: null };
        }
        if (/^\d(?:\.\d{1,2})?$/.test(s)) {
          var v = parseFloat(s);
          if (!isNaN(v) && v >= 0 && v <= 5.0) return { present: true, value: v };
        }
        return { present: false, value: null };
      }

      function extractFromHeaderAndRows(headers, dataRows) {
        var joined = headers.join('|');
        if ((joined.indexOf('课程') === -1 && joined.indexOf('科目') === -1) ||
            (joined.indexOf('学分') === -1 && joined.indexOf('成绩') === -1 && joined.indexOf('最终') === -1)) {
          return;
        }
        var nameIdx = -1, creditIdx = -1, scoreIdx = -1, gpaIdx = -1, catIdx = -1;
        var skipIdxMap = {};
        for (var i = 0; i < headers.length; i++) {
          var h = headers[i];
          if (nameIdx === -1 && (h.indexOf('课程名称') !== -1 || h === '课程' || h === '课程名')) nameIdx = i;
          if (creditIdx === -1 && h.indexOf('学分') !== -1 && h.indexOf('绩点') === -1) creditIdx = i;
          if (gpaIdx === -1 && h.indexOf('绩点') !== -1 && h.indexOf('学分绩点') === -1) gpaIdx = i;
          if (catIdx === -1 && (h.indexOf('类别') !== -1 || h.indexOf('性质') !== -1 || h.indexOf('类型') !== -1)) catIdx = i;
          if (h.indexOf('绩点') !== -1 || h.indexOf('序号') !== -1 || h.indexOf('代码') !== -1 ||
              h.indexOf('编号') !== -1 || h.indexOf('学年') !== -1 || h.indexOf('学期') !== -1 || h.indexOf('学时') !== -1) {
            skipIdxMap[i] = true;
          }
          if (h.indexOf('最终') !== -1) scoreIdx = i;
          else if (scoreIdx === -1 && (h === '总评成绩' || h === '总成绩' || h === '综合成绩' || h === '百分制成绩' || h === '课程成绩' || h === '成绩' || h === '总评')) scoreIdx = i;
        }
        if (nameIdx === -1) return;

        for (var rr = 0; rr < dataRows.length; rr++) {
          var tds = dataRows[rr].querySelectorAll('td');
          if (tds.length <= nameIdx) continue;
          var name = (tds[nameIdx].innerText || '').trim();
          if (!name || name === '总计' || name === '合计') continue;
          var credit = creditIdx >= 0 && tds[creditIdx] ? parseFloat((tds[creditIdx].innerText || '').trim()) : 2.0;
          if (isNaN(credit) || credit <= 0) credit = 2.0;
          var score = scoreIdx >= 0 && tds[scoreIdx] ? toNumericScore(tds[scoreIdx].innerText, false) : null;
          if (score === null) {
            for (var k = tds.length - 1; k >= 0; k--) {
              if (k === nameIdx || k === creditIdx || skipIdxMap[k]) continue;
              var tryScore = toNumericScore(tds[k].innerText, true);
              if (tryScore !== null) { score = tryScore; break; }
            }
          }
          if (score === null) continue;

          var catText = (catIdx >= 0 && tds[catIdx]) ? (tds[catIdx].innerText || '').trim() : '';
          var rowText = (dataRows[rr].innerText || '');
          var isElectiveNoGpa = isElectiveNoGpaText(catText) || isElectiveNoGpaText(rowText);
          var countInGpa = true, officialGp = null;

          if (gpaIdx >= 0 && tds[gpaIdx]) {
            var gpInfo = parseOfficialGpaCell(tds[gpaIdx].innerText);
            if (!gpInfo.present) {
              countInGpa = false;
            } else if (gpInfo.value > 0) {
              countInGpa = true;
              officialGp = gpInfo.value;
            } else {
              countInGpa = (score < 60 && !isElectiveNoGpa);
              if (countInGpa) officialGp = 0;
            }
          } else if (isElectiveNoGpa) {
            countInGpa = false;
          }

          if (!seen[name + '_' + credit + '_' + score]) {
            seen[name + '_' + credit + '_' + score] = true;
            results.push({ name: name, credit: credit, score: score, countInGpa: countInGpa, officialGradePoint: officialGp });
          }
        }
      }

      var docs = [];
      collectDocs(window, docs);
      for (var d = 0; d < docs.length; d++) {
        var splitTables = docs[d].querySelectorAll('.el-table, .ant-table');
        for (var st = 0; st < splitTables.length; st++) {
          var ths = splitTables[st].querySelectorAll('thead th');
          var hdr = [];
          for (var hi = 0; hi < ths.length; hi++) hdr.push((ths[hi].innerText || '').replace(/\s+/g, '').trim());
          var bodyRows = splitTables[st].querySelectorAll('tbody tr');
          if (hdr.length > 0 && bodyRows.length > 0) extractFromHeaderAndRows(hdr, bodyRows);
        }
        var tables = docs[d].querySelectorAll('table');
        for (var t = 0; t < tables.length; t++) {
          var rows = tables[t].querySelectorAll('tr');
          if (rows.length < 2) continue;
          for (var r = 0; r < Math.min(3, rows.length); r++) {
            var cells = rows[r].querySelectorAll('th,td');
            var texts = [];
            for (var c = 0; c < cells.length; c++) texts.push((cells[c].innerText || '').replace(/\s+/g, '').trim());
            var rest = [];
            for (var rr = r + 1; rr < rows.length; rr++) rest.push(rows[rr]);
            extractFromHeaderAndRows(texts, rest);
          }
        }
      }
      return JSON.stringify(results);
    })();
    """#

    /// 郑州大学教务考试安排高精度提取脚本（官方 JSON 优先 + 表格 / 卡片 DOM 解析）
    static let examExtractJS: String = #"""
    (function() {
      function collectFrames(win, docs, wins) {
        try {
          if (!win || !win.document) return;
          docs.push(win.document);
          wins.push(win);
          var frames = win.frames || [];
          for (var i = 0; i < frames.length; i++) collectFrames(frames[i], docs, wins);
        } catch (e) {}
      }

      function pad2(n) {
        var x = parseInt(n, 10);
        return (x < 10 ? '0' : '') + x;
      }

      function extractIsoDate(text) {
        var s = String(text || '');
        var m = s.match(/(20\d{2})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})/);
        if (!m) return '';
        var y = parseInt(m[1], 10), mo = parseInt(m[2], 10), d = parseInt(m[3], 10);
        if (mo < 1 || mo > 12 || d < 1 || d > 31) return '';
        return y + '-' + pad2(mo) + '-' + pad2(d);
      }

      function extractTimeRange(text) {
        var s = String(text || '').replace(/：/g, ':');
        var m = s.match(/(\d{1,2}:\d{2})\s*[-~～至到]\s*(\d{1,2}:\d{2})/);
        if (m) return m[1] + '-' + m[2];
        var m2 = s.match(/\b(\d{1,2}:\d{2})\b/);
        return m2 ? m2[1] : '';
      }

      function extractName(v) {
        if (!v) return '';
        if (typeof v === 'string') return v.trim();
        if (typeof v === 'object') {
          return String(v.nameZh || v.name || v.title || v.roomName || v.courseName || v.text || '').trim();
        }
        return '';
      }

      function cleanCourseName(raw) {
        return String(raw || '')
          .replace(/[\r\n]+/g, ' ')
          .replace(/[\(（][A-Za-z0-9_-]{4,}[\)）]$/g, '')
          .replace(/\s+/g, ' ')
          .trim();
      }

      function normalizeExamRecord(obj) {
        if (!obj || typeof obj !== 'object') return null;
        var course = cleanCourseName(
          extractName(obj.courseName || obj.course || obj.lessonName || obj.subjectName || obj.examCourseName || obj.kcmc)
        );
        var examTitle = cleanCourseName(extractName(obj.examName || obj.title || obj.batchName));
        if (!course && examTitle) course = examTitle;
        if (!course) return null;

        var dateCandidates = [
          obj.examDate, obj.examDateStr, obj.date, obj.examTime, obj.examTimeStr,
          obj.dateTimePlace, obj.startTime, obj.examStartTime, obj.beginTime, obj.kssj
        ];
        var dueDateIso = '';
        var timeRange = '';
        for (var i = 0; i < dateCandidates.length; i++) {
          var cand = dateCandidates[i];
          if (!cand) continue;
          var str = typeof cand === 'string' ? cand : (typeof cand === 'number' && cand > 1000000000000 ? new Date(cand).toISOString() : String(cand));
          if (!dueDateIso) dueDateIso = extractIsoDate(str);
          if (!timeRange) timeRange = extractTimeRange(str);
        }
        if (!timeRange && obj.startTime && obj.endTime) {
          var t1 = extractTimeRange(obj.startTime);
          var t2 = extractTimeRange(obj.endTime);
          if (t1 && t2 && t1 !== t2) timeRange = t1 + '-' + t2;
        }
        if (!dueDateIso) return null;

        var room = extractName(obj.roomName || obj.room || obj.examRoom || obj.examPlace || obj.place || obj.classroom || obj.ksdd || obj.jsmc);
        var building = extractName(obj.building || obj.campus || obj.xqmc);
        if (building && room && room.indexOf(building) === -1) {
          room = building + ' ' + room;
        } else if (!room && building) {
          room = building;
        }
        var seat = String(obj.seatNo || obj.seatNum || obj.seat || obj.examSeat || obj.zwh || '').trim();
        var examType = extractName(obj.examType || obj.examBatch || obj.examMode || obj.type || obj.kslx);

        return {
          courseName: course,
          title: examTitle && examTitle !== course ? (course + ' · ' + examTitle) : (course + (examType ? (' ' + examType) : ' 考试')),
          dueDateIso: dueDateIso,
          timeRange: timeRange,
          location: room,
          seatNo: seat,
          examType: examType
        };
      }

      function collectFromJson(obj, out, depth) {
        if (!obj || typeof obj !== 'object' || depth > 8) return;
        if (Array.isArray(obj)) {
          for (var i = 0; i < obj.length; i++) {
            var rec = normalizeExamRecord(obj[i]);
            if (rec) out.push(rec);
            else collectFromJson(obj[i], out, depth + 1);
          }
          return;
        }
        var recSelf = normalizeExamRecord(obj);
        if (recSelf) out.push(recSelf);
        var keys = Object.keys(obj);
        for (var k = 0; k < keys.length; k++) {
          var v = obj[keys[k]];
          if (v && typeof v === 'object') collectFromJson(v, out, depth + 1);
        }
      }

      function extractFromHeaderAndRows(headers, dataRows, out) {
        var joined = headers.join('|');
        var hasNameCol = joined.indexOf('课程') !== -1 || joined.indexOf('科目') !== -1 || joined.indexOf('考试名称') !== -1;
        var hasExamCol = joined.indexOf('考试时间') !== -1 || joined.indexOf('考试日期') !== -1 || joined.indexOf('考场') !== -1 ||
          joined.indexOf('考试地点') !== -1 || joined.indexOf('座号') !== -1 || joined.indexOf('座位') !== -1 ||
          (joined.indexOf('时间') !== -1 && (joined.indexOf('地点') !== -1 || joined.indexOf('教室') !== -1));
        if (!hasNameCol || !hasExamCol) return;

        var nameIdx = -1, dateIdx = -1, timeIdx = -1, placeIdx = -1, seatIdx = -1, typeIdx = -1, campusIdx = -1;
        for (var i = 0; i < headers.length; i++) {
          var h = headers[i];
          if (nameIdx === -1 && (h.indexOf('课程名称') !== -1 || h === '课程' || h === '课程名' || h.indexOf('科目') !== -1 || h.indexOf('考试名称') !== -1)) nameIdx = i;
          if (dateIdx === -1 && (h.indexOf('考试日期') !== -1 || h === '日期')) dateIdx = i;
          if (timeIdx === -1 && (h.indexOf('考试时间') !== -1 || h.indexOf('时间地点') !== -1 || h === '时间')) timeIdx = i;
          if (placeIdx === -1 && (h.indexOf('考试地点') !== -1 || h.indexOf('考场') !== -1 || h.indexOf('教室') !== -1 || h.indexOf('地点') !== -1)) placeIdx = i;
          if (seatIdx === -1 && (h.indexOf('座号') !== -1 || h.indexOf('座位') !== -1)) seatIdx = i;
          if (typeIdx === -1 && (h.indexOf('考试类型') !== -1 || h.indexOf('考试批次') !== -1 || h.indexOf('考试方式') !== -1 || h.indexOf('类型') !== -1)) typeIdx = i;
          if (campusIdx === -1 && h.indexOf('校区') !== -1) campusIdx = i;
        }
        if (nameIdx === -1) return;

        for (var r = 0; r < dataRows.length; r++) {
          var tds = dataRows[r].querySelectorAll('td');
          if (tds.length <= nameIdx) continue;
          var course = cleanCourseName(tds[nameIdx].innerText || '');
          if (!course || course === '合计' || course === '总计') continue;

          var rowText = (dataRows[r].innerText || '').replace(/\s+/g, ' ').trim();
          var dateText = dateIdx >= 0 && tds[dateIdx] ? (tds[dateIdx].innerText || '') : '';
          var timeText = timeIdx >= 0 && tds[timeIdx] ? (tds[timeIdx].innerText || '') : '';
          var dueDateIso = extractIsoDate(dateText) || extractIsoDate(timeText) || extractIsoDate(rowText);
          if (!dueDateIso) continue;

          var timeRange = extractTimeRange(timeText) || extractTimeRange(dateText) || extractTimeRange(rowText);
          var place = placeIdx >= 0 && tds[placeIdx] ? (tds[placeIdx].innerText || '').replace(/\s+/g, ' ').trim() : '';
          var campus = campusIdx >= 0 && tds[campusIdx] ? (tds[campusIdx].innerText || '').replace(/\s+/g, ' ').trim() : '';
          if (campus && place && place.indexOf(campus) === -1) place = campus + ' ' + place;
          else if (!place && campus) place = campus;
          var seat = seatIdx >= 0 && tds[seatIdx] ? (tds[seatIdx].innerText || '').replace(/\s+/g, ' ').trim() : '';
          var examType = typeIdx >= 0 && tds[typeIdx] ? (tds[typeIdx].innerText || '').replace(/\s+/g, ' ').trim() : '';

          out.push({
            courseName: course,
            title: course + (examType && examType.length <= 8 ? (' ' + examType) : ' 考试'),
            dueDateIso: dueDateIso,
            timeRange: timeRange,
            location: place,
            seatNo: seat,
            examType: examType
          });
        }
      }

      function parseDomTables(docs) {
        var out = [];
        for (var d = 0; d < docs.length; d++) {
          var splitTables = docs[d].querySelectorAll('.el-table, .ant-table');
          for (var st = 0; st < splitTables.length; st++) {
            var ths = splitTables[st].querySelectorAll('thead th');
            var hdr = [];
            for (var hi = 0; hi < ths.length; hi++) hdr.push((ths[hi].innerText || '').replace(/\s+/g, '').trim());
            var bodyRows = splitTables[st].querySelectorAll('tbody tr');
            if (hdr.length > 0 && bodyRows.length > 0) extractFromHeaderAndRows(hdr, bodyRows, out);
          }
          var tables = docs[d].querySelectorAll('table');
          for (var t = 0; t < tables.length; t++) {
            var rows = tables[t].querySelectorAll('tr');
            if (rows.length < 2) continue;
            for (var r = 0; r < Math.min(3, rows.length); r++) {
              var cells = rows[r].querySelectorAll('th,td');
              var texts = [];
              for (var c = 0; c < cells.length; c++) texts.push((cells[c].innerText || '').replace(/\s+/g, '').trim());
              var rest = [];
              for (var rr = r + 1; rr < rows.length; rr++) rest.push(rows[rr]);
              extractFromHeaderAndRows(texts, rest, out);
            }
          }
        }
        return out;
      }

      function formatExamTitle(course, examType) {
        if (!examType) return course + ' 考试';
        if (examType === '期末' || examType === '期中') return course + ' ' + examType + '考试';
        if (examType.length <= 8) return course + ' ' + examType;
        return course + ' 考试';
      }

      function isVisibleEl(el, doc) {
        try {
          if (!el) return false;
          var view = doc && doc.defaultView;
          if (view && typeof view.getComputedStyle === 'function') {
            var cur = el;
            while (cur && cur.nodeType === 1) {
              var cs = view.getComputedStyle(cur);
              if (cs && (cs.display === 'none' || cs.visibility === 'hidden')) return false;
              cur = cur.parentElement;
            }
          }
          if (el.style && (el.style.display === 'none' || el.style.visibility === 'hidden')) return false;
        } catch (e) {}
        return true;
      }

      var examTypeRe = /^(期末|期中|补考|缓考|重修|期末考试|期中考试|补考考试|闭卷|开卷|机考|笔试|考查)$/;
      var noiseLineRe = /^(未结束|已结束|进行中|正常|已安排|待安排|查看已结束|收起已结束|打印.*|选择学期[:：]?|刷新|返回|导出|考试信息|考试安排|我的考试|全部|更多|详情|准考证|座位号?[:：]?|考试地点[:：]?|考试时间[:：]?|考试类型[:：]?)$/;
      var locationLineRe = /^(主校区|南校区|北校区|东校区|新校区|老校区)|校区|教学楼|实验楼|综合楼|教室|实验室|机房|体育馆|礼堂|考场|[东南西北中]\d+[_-]\d+|\b\d{1,2}[-_]\d{3}\b/;
      var semesterRe = /^20\d{2}-20\d{2}-\d$/;
      var pureCodeRe = /^[A-Za-z0-9_-]{4,}$/;

      function parseSingleExamBlock(tokens) {
        if (!tokens || !tokens.length) return null;
        var dueDateIso = '';
        var timeRange = '';
        var location = '';
        var seatNo = '';
        var examType = '';
        var courseCandidates = [];

        for (var i = 0; i < tokens.length; i++) {
          var tok = String(tokens[i] || '').replace(/\s+/g, ' ').trim();
          if (!tok || noiseLineRe.test(tok) || semesterRe.test(tok)) continue;

          var d = extractIsoDate(tok);
          var t = extractTimeRange(tok);
          if (d && !dueDateIso) dueDateIso = d;
          if (t && !timeRange) timeRange = t;

          var seatM = tok.match(/(?:座号|座位号?|号位)\s*[:：]?\s*([A-Za-z0-9-]+)/);
          if (seatM && !seatNo) {
            seatNo = seatM[1];
            if (tok.replace(seatM[0], '').trim().length < 2) continue;
          }

          if (examTypeRe.test(tok)) {
            if (!examType) examType = tok;
            continue;
          }

          if (d || t) {
            var stripped = tok
              .replace(/20\d{2}\s*[-/.年]\s*\d{1,2}\s*[-/.月]\s*\d{1,2}日?/g, '')
              .replace(/\d{1,2}[:：]\d{2}\s*[-~～至到]\s*\d{1,2}[:：]\d{2}/g, '')
              .replace(/\b\d{1,2}[:：]\d{2}\b/g, '')
              .replace(/[()（）\[\]【】\s]/g, '')
              .trim();
            if (stripped.length < 2) continue;
          }

          if (locationLineRe.test(tok)) {
            if (!location) location = tok;
            continue;
          }

          if (!pureCodeRe.test(tok) && tok.length >= 2) {
            courseCandidates.push(tok);
          }
        }

        if (!dueDateIso || courseCandidates.length === 0) return null;
        var course = cleanCourseName(courseCandidates[0]);
        if (!course) return null;

        return {
          courseName: course,
          title: formatExamTitle(course, examType),
          dueDateIso: dueDateIso,
          timeRange: timeRange,
          location: location,
          seatNo: seatNo,
          examType: examType
        };
      }

      function parseDomExamBlocks(docs) {
        var out = [];
        var dateGlobalRe = /20\d{2}\s*[-/.年]\s*\d{1,2}\s*[-/.月]\s*\d{1,2}/g;
        for (var d = 0; d < docs.length; d++) {
          var candidates = docs[d].querySelectorAll('tr, li, [class*="exam"], [class*="item"], [class*="row"], [class*="card"]');
          for (var i = 0; i < candidates.length; i++) {
            var el = candidates[i];
            if (!isVisibleEl(el, docs[d])) continue;
            var txt = (el.innerText || '').trim();
            if (txt.length < 10 || txt.length > 420) continue;
            var matches = txt.match(dateGlobalRe);
            if (!matches || matches.length !== 1) continue;
            var tokens = txt.split(/[\r\n\t]+/).map(function(s){ return s.trim(); }).filter(Boolean);
            var rec = parseSingleExamBlock(tokens);
            if (rec) out.push(rec);
          }
        }
        return out;
      }

      function parseTextBlocks(docs) {
        var out = [];
        for (var d = 0; d < docs.length; d++) {
          if (!docs[d].body) continue;
          var rawText = docs[d].body.innerText || '';
          var tokens = rawText.split(/[\r\n\t]+/).map(function(s){ return s.trim(); }).filter(Boolean);
          for (var i = 0; i < tokens.length; i++) {
            if (!extractIsoDate(tokens[i])) continue;
            var block = [tokens[i]];
            for (var j = i + 1; j < Math.min(tokens.length, i + 8); j++) {
              if (extractIsoDate(tokens[j])) break;
              if (/^(查看已结束|收起已结束|打印)/.test(tokens[j])) break;
              block.push(tokens[j]);
            }
            var rec = parseSingleExamBlock(block);
            if (rec) out.push(rec);
          }
        }
        return out;
      }

      function dedupe(items) {
        var seen = {}, res = [];
        for (var i = 0; i < items.length; i++) {
          var it = items[i];
          var key = (it.courseName || it.title) + '|' + it.dueDateIso + '|' + (it.timeRange || '');
          if (!seen[key]) {
            seen[key] = true;
            res.push(it);
          }
        }
        return res;
      }

      var docs = [], wins = [];
      collectFrames(window, docs, wins);

      var jsonItems = [];
      try {
        var root = window.top || window;
        var payloads = root.__ZZU_CAPTURED_EXAM_PAYLOADS__ || [];
        for (var p = payloads.length - 1; p >= 0; p--) {
          var tmp = [];
          collectFromJson(payloads[p].data, tmp, 0);
          if (tmp.length > 0) {
            jsonItems = dedupe(tmp);
            break;
          }
        }
      } catch (e) {}

      if (jsonItems.length > 0) {
        return JSON.stringify({ source: '教务官方考试接口（高精度）', items: jsonItems });
      }

      var tableItems = dedupe(parseDomTables(docs));
      if (tableItems.length > 0) {
        return JSON.stringify({ source: '郑大教务考试表格解析', items: tableItems });
      }

      var blockItems = dedupe(parseDomExamBlocks(docs));
      if (blockItems.length > 0) {
        return JSON.stringify({ source: '郑大教务考试列表解析', items: blockItems });
      }

      var textItems = dedupe(parseTextBlocks(docs));
      return JSON.stringify({ source: '郑大教务考试文本解析', items: textItems });
    })();
    """#
}
