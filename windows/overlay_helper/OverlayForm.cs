using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Net;
using System.Net.Sockets;
using System.IO;
using System.Windows.Forms;

namespace OverlayHelper
{
    public class OverlayForm : Form
    {
        private readonly WhiteCatControl _catControl;
        private readonly NotifyIcon _trayIcon;
        private readonly Random _rnd = new Random();
        private TcpListener? _ipcListener;
        private readonly int _ipcPort = 45678;
        private readonly string _logPath = Path.Combine(Path.GetTempPath(), "OverlayHelper.log");
        private bool _running = true;
        private bool _sequenceRunning = false;
        private int _sleepCountdownSeconds = 25 * 60;

        // Win32 constants
        private const int WS_EX_TRANSPARENT = 0x20;
        private const int WS_EX_LAYERED = 0x80000;
        private const int GWL_EXSTYLE = -20;

        [DllImport("user32.dll")]
        private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

        [DllImport("user32.dll")]
        private static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

        public OverlayForm()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.Lime;
            TransparencyKey = Color.Lime;
            Width = 160;
            Height = 160;

            _catControl = new WhiteCatControl
            {
                Dock = DockStyle.Fill,
                BackColor = Color.Transparent,
                CatScale = 1.0f,
            };

            Controls.Add(_catControl);

            // Tray icon
            _trayIcon = new NotifyIcon
            {
                Visible = true,
                Icon = SystemIcons.Application,
                Text = "Hatırlatıcı Kedi",
            };
            var ctx = new ContextMenuStrip();
            ctx.Items.Add("Çıkış", null, (s, e) => Application.Exit());
            ctx.Items.Add("Duraklat/Devam Et", null, (s, e) => { _running = !_running; });
            _trayIcon.ContextMenuStrip = ctx;

            Shown += OverlayForm_Shown;
            FormClosing += (s, e) => { _trayIcon.Visible = false; StopIpcServer(); };
        }

        private void Log(string message)
        {
            try
            {
                File.AppendAllText(_logPath, $"{DateTime.Now:O} {message}{Environment.NewLine}");
            }
            catch { }
        }

        private void OverlayForm_Shown(object? sender, EventArgs e)
        {
            Log("OverlayForm shown.");
            MakeClickThrough();
            PositionBottomRight();
            StartIpcServer().ContinueWith(t =>
            {
                if (t.Exception != null)
                {
                    Log($"StartIpcServer failed: {t.Exception.InnerException}");
                }
            }, TaskContinuationOptions.OnlyOnFaulted);
            _ = RunIdleTimerAsync();
        }

        private async Task StartIpcServer()
        {
            try
            {
                Log($"Starting IPC server on port {_ipcPort}...");
                _ipcListener = new TcpListener(IPAddress.Loopback, _ipcPort);
                _ipcListener.Start();
                Log("IPC server started.");
                while (_ipcListener != null)
                {
                    var client = await _ipcListener.AcceptTcpClientAsync();
                    _ = HandleClientAsync(client);
                }
            }
            catch (ObjectDisposedException)
            {
                Log("IPC server stopped due to disposal.");
            }
            catch (Exception ex)
            {
                Log($"IPC server exception: {ex}");
            }
        }

        private async Task HandleClientAsync(TcpClient client)
        {
            try
            {
                using (client)
                using (var stream = client.GetStream())
                using (var reader = new StreamReader(stream))
                {
                    var line = await reader.ReadLineAsync();
                    if (line != null)
                    {
                        var cmd = line.Trim().ToUpperInvariant();
                        Log($"Received IPC command: {cmd}");
                        ProcessIpcCommand(cmd);
                    }
                }
            }
            catch (Exception ex)
            {
                Log($"HandleClientAsync exception: {ex}");
            }
        }

        private void StopIpcServer()
        {
            try
            {
                _ipcListener?.Stop();
                _ipcListener = null;
            }
            catch { }
        }

        private void ProcessIpcCommand(string cmd)
        {
            // commands: SHOW, HIDE, TOGGLE, ANIMATE, PAUSE, RESUME
            try
            {
                BeginInvoke(new Action(() =>
                {
                    switch (cmd)
                    {
                        case "SHOW":
                            Visible = true; BringToFront();
                            break;
                        case "HIDE":
                            Visible = false;
                            break;
                        case "TOGGLE":
                            Visible = !Visible;
                            break;
                        case "ANIMATE":
                            if (!_sequenceRunning)
                            {
                                _sleepCountdownSeconds = 0;
                            }
                            break;
                        case "PAUSE":
                            _running = false;
                            break;
                        case "RESUME":
                            _running = true;
                            break;
                    }
                }));
            }
            catch { }
        }

        private void MakeClickThrough()
        {
            var ex = GetWindowLong(Handle, GWL_EXSTYLE);
            SetWindowLong(Handle, GWL_EXSTYLE, ex | WS_EX_LAYERED | WS_EX_TRANSPARENT);
        }

        private void PositionBottomRight()
        {
            var wa = Screen.PrimaryScreen.WorkingArea;
            Left = wa.Right - Width - 12;
            Top = wa.Bottom - Height - 12;
        }


        private async Task RunIdleTimerAsync()
        {
            while (true)
            {
                while (!_running)
                {
                    await Task.Delay(1000);
                }

                if (_sleepCountdownSeconds > 0)
                {
                    _catControl.Expression = WhiteCatExpression.Sleeping;
                    _catControl.CountdownText = TimeSpan.FromSeconds(_sleepCountdownSeconds).ToString(@"mm\:ss");
                    _catControl.Invalidate();
                    await Task.Delay(1000);
                    _sleepCountdownSeconds--;
                    continue;
                }

                if (!_sequenceRunning)
                {
                    _ = StartShowSequenceAsync();
                }

                await Task.Delay(500);
            }
        }

        private async Task StartShowSequenceAsync()
        {
            _sequenceRunning = true;
            _catControl.CountdownText = string.Empty;
            _catControl.Expression = WhiteCatExpression.Awake;
            _catControl.TailPhase = 0f;
            _catControl.Invalidate();

            // Make clickable while animating
            var ex = GetWindowLong(Handle, GWL_EXSTYLE);
            SetWindowLong(Handle, GWL_EXSTYLE, ex & ~WS_EX_TRANSPARENT);

            var wa = Screen.PrimaryScreen.WorkingArea;
            var centerX = wa.Left + (wa.Width - Width) / 2;
            var centerY = wa.Top + (wa.Height - Height) / 2;
            var startX = Left;
            var startY = Top;

            int steps = 50;
            for (int i = 0; i <= steps; i++)
            {
                var t = i / (double)steps;
                Left = startX + (int)((centerX - startX) * t);
                Top = startY + (int)((centerY - startY) * t);
                _catControl.CatScale = 1.0f + (float)(0.8f * t);
                _catControl.TailPhase = (float)(Math.Sin(t * Math.PI * 4) * 0.4f);
                _catControl.Invalidate();
                await Task.Delay(14);
            }

            _catControl.Expression = WhiteCatExpression.Happy;
            await Task.Delay(800);
            _catControl.Expression = WhiteCatExpression.Playful;
            _catControl.TailPhase = 0.6f;
            _catControl.Invalidate();

            await PerformCenterActionsAsync();

            for (int i = 0; i <= steps; i++)
            {
                var t = i / (double)steps;
                Left = centerX + (int)((startX - centerX) * t);
                Top = centerY + (int)((startY - centerY) * t);
                _catControl.CatScale = 1.8f - (float)(0.8f * t);
                _catControl.TailPhase = (float)(Math.Sin((1 - t) * Math.PI * 4) * 0.4f);
                _catControl.Invalidate();
                await Task.Delay(14);
            }

            _catControl.Expression = WhiteCatExpression.Sleeping;
            _catControl.CatScale = 1.0f;
            _catControl.Invalidate();
            _sleepCountdownSeconds = 25 * 60;
            _catControl.CountdownText = TimeSpan.FromSeconds(_sleepCountdownSeconds).ToString(@"mm\:ss");
            _catControl.Invalidate();

            ex = GetWindowLong(Handle, GWL_EXSTYLE);
            SetWindowLong(Handle, GWL_EXSTYLE, ex | WS_EX_TRANSPARENT);
            _sequenceRunning = false;
        }

        private async Task PerformCenterActionsAsync()
        {
            _catControl.ShowCenterCountdown = true;
            int seconds = 120;
            for (int i = 0; i < seconds; i++)
            {
                if (!_running)
                {
                    await Task.Delay(1000);
                    i--;
                    continue;
                }

                _catControl.CountdownText = TimeSpan.FromSeconds(seconds - i).ToString(@"mm\:ss");
                _catControl.TailPhase = (float)(Math.Sin(i / 2.0) * 0.7f);
                _catControl.Expression = i % 30 < 15 ? WhiteCatExpression.Playful : WhiteCatExpression.Content;
                _catControl.Invalidate();
                await Task.Delay(1000);
            }

            _catControl.ShowCenterCountdown = false;
            _catControl.CountdownText = string.Empty;
            _catControl.Expression = WhiteCatExpression.Content;
            _catControl.Invalidate();
            await Task.Delay(600);
        }

        private Task InvokeAsync(Func<Task> action)
        {
            var tcs = new TaskCompletionSource<object?>();
            try
            {
                BeginInvoke(new Action(async () =>
                {
                    try { await action(); tcs.SetResult(null); }
                    catch (Exception ex) { tcs.SetException(ex); }
                }));
            }
            catch (Exception ex) { tcs.SetException(ex); }
            return tcs.Task;
        }
    }

    public enum WhiteCatExpression
    {
        Neutral,
        Sleeping,
        Awake,
        Happy,
        Content,
        Playful
    }

    public class WhiteCatControl : Control
    {
        private float _catScale = 1.0f;
        public float CatScale
        {
            get => _catScale;
            set
            {
                _catScale = value;
                Invalidate();
            }
        }

        private WhiteCatExpression _expression = WhiteCatExpression.Neutral;
        public WhiteCatExpression Expression
        {
            get => _expression;
            set
            {
                _expression = value;
                Invalidate();
            }
        }

        private float _tailPhase = 0f;
        public float TailPhase
        {
            get => _tailPhase;
            set
            {
                _tailPhase = value;
                Invalidate();
            }
        }

        private bool _showCenterCountdown = false;
        public bool ShowCenterCountdown
        {
            get => _showCenterCountdown;
            set
            {
                _showCenterCountdown = value;
                Invalidate();
            }
        }

        private string _countdownText = string.Empty;
        public string CountdownText
        {
            get => _countdownText;
            set
            {
                _countdownText = value;
                Invalidate();
            }
        }

        public WhiteCatControl()
        {
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            UpdateStyles();
            BackColor = Color.Transparent;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            var w = ClientSize.Width;
            var h = ClientSize.Height;
            var size = Math.Min(w, h) * 0.8f * CatScale;
            var centerX = w / 2f;
            var centerY = h / 2f + size * 0.05f;

            var bodyWidth = size * 0.88f;
            var bodyHeight = size * 0.52f;
            var bodyTop = centerY - bodyHeight * 0.15f;
            var bodyRect = new RectangleF(centerX - bodyWidth / 2, bodyTop, bodyWidth, bodyHeight);

            var headSize = size * 0.52f;
            var headRect = new RectangleF(centerX - headSize / 2, bodyTop - headSize * 0.65f, headSize, headSize);
            var earLeft = new PointF(headRect.Left + headSize * 0.2f, headRect.Top + headSize * 0.22f);
            var earRight = new PointF(headRect.Right - headSize * 0.2f, headRect.Top + headSize * 0.22f);

            using var bodyPath = new GraphicsPath();
            bodyPath.AddEllipse(bodyRect);
            bodyPath.AddEllipse(new RectangleF(bodyRect.Right - bodyWidth * 0.25f, bodyRect.Top + bodyHeight * 0.1f, bodyWidth * 0.38f, bodyHeight * 0.6f));
            using var bodyBrush = new PathGradientBrush(bodyPath)
            {
                CenterColor = Color.FromArgb(255, 250, 250, 250),
                SurroundColors = new[] { Color.FromArgb(230, 220, 220, 220) },
                CenterPoint = new PointF(centerX, bodyRect.Top + bodyHeight * 0.3f)
            };
            using var bodyPen = new Pen(Color.FromArgb(180, 170, 170, 170), Math.Max(3f, size * 0.03f)) { LineJoin = LineJoin.Round };
            g.FillPath(bodyBrush, bodyPath);
            g.DrawPath(bodyPen, bodyPath);

            var tailStart = new PointF(bodyRect.Right - bodyWidth * 0.08f, bodyRect.Top + bodyHeight * 0.55f);
            var tailEnd = new PointF(bodyRect.Right + size * 0.35f, bodyRect.Top + bodyHeight * 0.15f + TailPhase * size * 0.1f);
            var tailControl1 = new PointF(bodyRect.Right + size * 0.12f, bodyRect.Top + bodyHeight * 0.35f + TailPhase * size * 0.09f);
            var tailControl2 = new PointF(bodyRect.Right + size * 0.25f, bodyRect.Top + bodyHeight * 0.2f + TailPhase * size * 0.13f);
            using var tailPath = new GraphicsPath();
            tailPath.AddBezier(tailStart, tailControl1, tailControl2, tailEnd);
            using var tailPen = new Pen(Color.FromArgb(255, 245, 245, 245), Math.Max(12f, size * 0.1f)) { LineJoin = LineJoin.Round, EndCap = LineCap.Round, StartCap = LineCap.Round };
            g.DrawPath(tailPen, tailPath);
            g.DrawPath(new Pen(Color.FromArgb(170, 170, 170), Math.Max(2f, size * 0.02f)) { LineJoin = LineJoin.Round }, tailPath);

            using var headPath = new GraphicsPath();
            headPath.AddEllipse(headRect);
            using var headBrush = new PathGradientBrush(headPath)
            {
                CenterColor = Color.FromArgb(255, 252, 252, 252),
                SurroundColors = new[] { Color.FromArgb(235, 220, 220, 220) },
                CenterPoint = new PointF(headRect.Left + headRect.Width * 0.45f, headRect.Top + headRect.Height * 0.35f)
            };
            using var headPen = new Pen(Color.FromArgb(170, 170, 170), Math.Max(2f, size * 0.025f)) { LineJoin = LineJoin.Round };
            g.FillPath(headBrush, headPath);
            g.DrawPath(headPen, headPath);

            var earSize = headSize * 0.22f;
            var leftEar = new PointF[]
            {
                new PointF(earLeft.X - earSize * 0.4f, earLeft.Y + earSize),
                new PointF(earLeft.X, earLeft.Y - earSize * 0.25f),
                new PointF(earLeft.X + earSize * 0.4f, earLeft.Y + earSize),
            };
            var rightEar = new PointF[]
            {
                new PointF(earRight.X - earSize * 0.4f, earRight.Y + earSize),
                new PointF(earRight.X, earRight.Y - earSize * 0.25f),
                new PointF(earRight.X + earSize * 0.4f, earRight.Y + earSize),
            };
            using var earBrush = new SolidBrush(Color.FromArgb(255, 245, 245, 245));
            g.FillPolygon(earBrush, leftEar);
            g.DrawPolygon(bodyPen, leftEar);
            g.FillPolygon(earBrush, rightEar);
            g.DrawPolygon(bodyPen, rightEar);

            var innerEarOffset = earSize * 0.14f;
            using var innerEarBrush = new SolidBrush(Color.FromArgb(220, 220, 190, 205));
            g.FillPolygon(innerEarBrush, new PointF[]
            {
                new PointF(leftEar[0].X + innerEarOffset * 0.4f, leftEar[0].Y - innerEarOffset),
                new PointF(leftEar[1].X, leftEar[1].Y + innerEarOffset * 0.2f),
                new PointF(leftEar[2].X - innerEarOffset * 0.4f, leftEar[2].Y - innerEarOffset),
            });
            g.FillPolygon(innerEarBrush, new PointF[]
            {
                new PointF(rightEar[0].X + innerEarOffset * 0.4f, rightEar[0].Y - innerEarOffset),
                new PointF(rightEar[1].X, rightEar[1].Y + innerEarOffset * 0.2f),
                new PointF(rightEar[2].X - innerEarOffset * 0.4f, rightEar[2].Y - innerEarOffset),
            });

            var eyeOffsetX = headSize * 0.2f;
            var eyeOffsetY = headSize * 0.08f;
            var eyeWidth = headSize * 0.16f;
            var eyeHeight = headSize * 0.12f;
            if (Expression == WhiteCatExpression.Sleeping)
            {
                using var sleepyPen = new Pen(Color.FromArgb(170, 90, 90, 90), Math.Max(2f, size * 0.02f)) { StartCap = LineCap.Round, EndCap = LineCap.Round };
                g.DrawBezier(sleepyPen, centerX - eyeOffsetX - eyeWidth / 2, headRect.Top + eyeOffsetY + eyeHeight / 2, centerX - eyeOffsetX - eyeWidth / 4, headRect.Top + eyeOffsetY - eyeHeight / 3, centerX - eyeOffsetX + eyeWidth / 4, headRect.Top + eyeOffsetY - eyeHeight / 3, centerX - eyeOffsetX + eyeWidth / 2, headRect.Top + eyeOffsetY + eyeHeight / 2);
                g.DrawBezier(sleepyPen, centerX + eyeOffsetX - eyeWidth / 2, headRect.Top + eyeOffsetY + eyeHeight / 2, centerX + eyeOffsetX - eyeWidth / 4, headRect.Top + eyeOffsetY - eyeHeight / 3, centerX + eyeOffsetX + eyeWidth / 4, headRect.Top + eyeOffsetY - eyeHeight / 3, centerX + eyeOffsetX + eyeWidth / 2, headRect.Top + eyeOffsetY + eyeHeight / 2);
            }
            else
            {
                var eyeBrush = new LinearGradientBrush(new RectangleF(centerX - eyeOffsetX - eyeWidth / 2, headRect.Top + eyeOffsetY, eyeWidth, eyeHeight), Color.FromArgb(255, 110, 110, 110), Color.FromArgb(255, 40, 40, 40), 90f);
                g.FillEllipse(eyeBrush, centerX - eyeOffsetX - eyeWidth / 2, headRect.Top + eyeOffsetY, eyeWidth, eyeHeight);
                g.FillEllipse(eyeBrush, centerX + eyeOffsetX - eyeWidth / 2, headRect.Top + eyeOffsetY, eyeWidth, eyeHeight);
                using var pupilBrush = new SolidBrush(Color.FromArgb(255, 20, 20, 20));
                g.FillEllipse(pupilBrush, centerX - eyeOffsetX - eyeWidth * 0.12f, headRect.Top + eyeOffsetY + eyeHeight * 0.2f, eyeWidth * 0.18f, eyeHeight * 0.4f);
                g.FillEllipse(pupilBrush, centerX + eyeOffsetX - eyeWidth * 0.12f, headRect.Top + eyeOffsetY + eyeHeight * 0.2f, eyeWidth * 0.18f, eyeHeight * 0.4f);
                using var eyeHighlight = new SolidBrush(Color.FromArgb(180, 255, 255, 255));
                g.FillEllipse(eyeHighlight, centerX - eyeOffsetX - eyeWidth * 0.3f, headRect.Top + eyeOffsetY + eyeHeight * 0.15f, eyeWidth * 0.12f, eyeHeight * 0.12f);
                g.FillEllipse(eyeHighlight, centerX + eyeOffsetX - eyeWidth * 0.3f, headRect.Top + eyeOffsetY + eyeHeight * 0.15f, eyeWidth * 0.12f, eyeHeight * 0.12f);
            }

            var noseWidth = headSize * 0.08f;
            var noseHeight = headSize * 0.05f;
            var noseTop = new PointF(centerX, headRect.Top + headRect.Height * 0.45f);
            var nosePoints = new PointF[]
            {
                new PointF(noseTop.X, noseTop.Y),
                new PointF(noseTop.X - noseWidth, noseTop.Y + noseHeight),
                new PointF(noseTop.X + noseWidth, noseTop.Y + noseHeight),
            };
            using var noseBrush = new SolidBrush(Color.FromArgb(220, 190, 200, 210));
            g.FillPolygon(noseBrush, nosePoints);
            g.DrawPolygon(new Pen(Color.FromArgb(170, 160, 120, 130), Math.Max(1.5f, size * 0.015f)), nosePoints);

            using var facePen = new Pen(Color.FromArgb(170, 140, 140, 140), Math.Max(1.5f, size * 0.015f)) { LineJoin = LineJoin.Round, StartCap = LineCap.Round, EndCap = LineCap.Round };
            if (Expression == WhiteCatExpression.Happy)
            {
                g.DrawArc(facePen, centerX - headSize * 0.12f, noseTop.Y + noseHeight * 0.4f, headSize * 0.24f, headSize * 0.14f, 0, 180);
            }
            else if (Expression == WhiteCatExpression.Content || Expression == WhiteCatExpression.Playful)
            {
                g.DrawArc(facePen, centerX - headSize * 0.16f, noseTop.Y + noseHeight * 0.5f, headSize * 0.32f, headSize * 0.16f, 0, 180);
            }
            else
            {
                g.DrawLine(facePen, noseTop.X - noseWidth * 0.6f, noseTop.Y + noseHeight * 1.2f, noseTop.X - headSize * 0.12f, noseTop.Y + noseHeight * 1.4f);
                g.DrawLine(facePen, noseTop.X + noseWidth * 0.6f, noseTop.Y + noseHeight * 1.2f, noseTop.X + headSize * 0.12f, noseTop.Y + noseHeight * 1.4f);
            }

            var whiskerPen = new Pen(Color.FromArgb(170, 140, 140, 140), Math.Max(1f, size * 0.008f)) { StartCap = LineCap.Round, EndCap = LineCap.Round };
            g.DrawLine(whiskerPen, noseTop.X - noseWidth * 0.5f, noseTop.Y + noseHeight * 1.1f, noseTop.X - headSize * 0.3f, noseTop.Y + noseHeight * 0.7f);
            g.DrawLine(whiskerPen, noseTop.X - noseWidth * 0.5f, noseTop.Y + noseHeight * 1.3f, noseTop.X - headSize * 0.3f, noseTop.Y + noseHeight * 1.2f);
            g.DrawLine(whiskerPen, noseTop.X + noseWidth * 0.5f, noseTop.Y + noseHeight * 1.1f, noseTop.X + headSize * 0.3f, noseTop.Y + noseHeight * 0.7f);
            g.DrawLine(whiskerPen, noseTop.X + noseWidth * 0.5f, noseTop.Y + noseHeight * 1.3f, noseTop.X + headSize * 0.3f, noseTop.Y + noseHeight * 1.2f);

            for (int i = 0; i < 5; i++)
            {
                using var furPen = new Pen(Color.FromArgb(100, 200, 200, 200), Math.Max(1f, size * 0.006f));
                var start = new PointF(bodyRect.Left + bodyWidth * 0.15f + i * bodyWidth * 0.1f, bodyRect.Top + bodyHeight * 0.15f + i * bodyHeight * 0.08f);
                var end = new PointF(start.X + bodyWidth * 0.08f, start.Y + bodyHeight * 0.1f);
                g.DrawBezier(furPen, start, new PointF(start.X + bodyWidth * 0.02f, start.Y + bodyHeight * 0.04f), new PointF(end.X - bodyWidth * 0.02f, end.Y - bodyHeight * 0.02f), end);
            }

            if (!string.IsNullOrEmpty(CountdownText))
            {
                using var font = new Font(FontFamily.GenericSansSerif, Math.Max(10f, size * 0.1f), FontStyle.Bold);
                var textSize = g.MeasureString(CountdownText, font);
                var textRect = new RectangleF(centerX - textSize.Width / 2, bodyRect.Bottom + size * 0.02f, textSize.Width, textSize.Height);
                using var bgBrush = new SolidBrush(Color.FromArgb(190, 0, 0, 0));
                g.FillRectangle(bgBrush, textRect);
                g.DrawString(CountdownText, font, Brushes.White, textRect);
            }
        }
    }
}
