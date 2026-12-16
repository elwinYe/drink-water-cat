using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Windows.Forms;
using System.IO;
using System.Runtime.InteropServices;
using System.Diagnostics;
using P=System.IntPtr;

// The Windows layered window uses the alpha of each pixel for hit testing.
class Pet:Form {
 [StructLayout(LayoutKind.Sequential, Pack=1)]
 struct Blend {public byte op,flags,alpha,format;}
 [DllImport("user32")] static extern bool UpdateLayeredWindow(P hwnd,P dst,ref Point location,ref Size size,P src,ref Point origin,int key,ref Blend blend,int flags);
 [DllImport("gdi32")] static extern P CreateCompatibleDC(P dc);
 [DllImport("gdi32")] static extern P SelectObject(P dc,P obj);
 [DllImport("gdi32")] static extern bool DeleteObject(P obj);
 [DllImport("gdi32")] static extern bool DeleteDC(P dc);
 [DllImport("user32")] static extern uint GetDpiForWindow(P h);
 protected override CreateParams CreateParams {get{var p=base.CreateParams;p.ExStyle|=0x80000|0x08000000|0x80;return p;}}
 protected override bool ShowWithoutActivation{get{return true;}}
 readonly Timer timer=new Timer();
 readonly Stopwatch clock=Stopwatch.StartNew();
 readonly string file;
 readonly Action open;
 readonly Art art;
 Point down,initial;
 bool held,moved,inside;
 public bool Interactive=true;
 public int Seconds=-1;
 public bool Counter=true;

 public int LogicalWidth=180;
 readonly Random random=new Random();
 double awake=-100,leave=-100,drink=-100,nextWash=62,wash=-100;
 void ScheduleWash(){nextWash=Time+random.Next(65,141);}
 public void Wash(){
  if(Time-drink<WholeCat.End)return;
  wash=Time;ScheduleWash();Render();
 }
 double Time {get{return clock.Elapsed.TotalSeconds;}}
 public Pet(string folder,Action onOpen,ContextMenuStrip menu){
  FormBorderStyle=FormBorderStyle.None;ShowInTaskbar=false;TopMost=true;
  Text="喝水猫 · 桌宠";AutoScaleMode=AutoScaleMode.None;StartPosition=FormStartPosition.Manual;
  open=onOpen;ContextMenuStrip=menu;Cursor=Cursors.Hand;
  file=Path.Combine(folder,"pet-position");
  art=new Art(Path.Combine(Application.StartupPath,"data"));
  ResizePet();Home();
  if(File.Exists(file)){
   var s=File.ReadAllLines(file);int x,y;
   if(s.Length==2&&int.TryParse(s[0],out x)&&int.TryParse(s[1],out y))Place(new Point(x,y));
  }
  timer.Tick+=delegate{Render();};
  VisibleChanged+=delegate{timer.Enabled=Visible||reminder!=P.Zero;if(Visible)Render();};
 }
 public void ResizePet(){
  int w=(int)Math.Round(LogicalWidth*GetDpiForWindow(Handle)/96.0);
  int bottom=Bottom;
  Size=new Size(w,(int)Math.Round(w*.75));
  Place(new Point(Left,bottom-Height));
 }
 public void Home(){
  var r=Screen.PrimaryScreen.WorkingArea;
  Place(new Point(r.Right-Width-18,r.Bottom-Height-4));
 }
 void Place(Point p){
  var r=Screen.FromPoint(p).WorkingArea;
  Location=new Point(Math.Max(r.Left,Math.Min(p.X,r.Right-Width)),Math.Max(r.Top,Math.Min(p.Y,r.Bottom-Height)));
 }
 public void SavePlace(){try{File.WriteAllLines(file,new[]{Left.ToString(),Top.ToString()});}catch(IOException){}}
 public Action<P> Completed;
 P reminder;
 public void Drink(){if(reminder==P.Zero)Drink(P.Zero);}
 public void Drink(P id){
  reminder=id;timer.Enabled=true;
  drink=Time;wash=awake=leave=-100;ScheduleWash();Render();
 }
 protected override void OnMouseEnter(EventArgs e){
  base.OnMouseEnter(e);inside=true;
  if(Interactive&&Time-drink>=WholeCat.End){
   if(Time-leave>5)awake=Time-wash<9.7?wash:Time;
   wash=-100;ScheduleWash();
   leave=double.PositiveInfinity;Render();
  }
 }
 protected override void OnMouseLeave(EventArgs e){
  base.OnMouseLeave(e);inside=false;if(double.IsPositiveInfinity(leave))leave=Time;
 }
 protected override void OnMouseDown(MouseEventArgs e){
  base.OnMouseDown(e);if(e.Button!=MouseButtons.Left)return;
  held=Capture=true;moved=false;down=Cursor.Position;initial=Location;
 }
 protected override void OnMouseMove(MouseEventArgs e){
  base.OnMouseMove(e);if(!held)return;
  int x=Cursor.Position.X-down.X,y=Cursor.Position.Y-down.Y;
  if(Math.Abs(x)+Math.Abs(y)>4)moved=true;
  if(moved)Place(new Point(initial.X+x,initial.Y+y));
 }
 protected override void OnMouseUp(MouseEventArgs e){
  base.OnMouseUp(e);if(!held||e.Button!=MouseButtons.Left)return;
  held=Capture=false;if(moved)SavePlace();else open();
 }
 void Render(){
  double t=Time,d=t-drink,w=Interactive?t-awake:100,rest=Interactive?t-leave-5:100;
  bool drinking=d<WholeCat.End;
  if(t>=nextWash&&!drinking&&!inside&&!held&&rest>10){wash=t;ScheduleWash();}
  if(!drinking&&t-wash<9.7){
   w=t-wash;
   rest=t-wash-8.7;
  }
  // Sleep is quiet. Run gestures on a faster clock, independent of the countdown.
  int delay=drinking||rest<1?16:45;
  if(timer.Interval!=delay)timer.Interval=delay;
  using(var frame=art.Draw(Width,Height,t,d,w,rest,Counter,Seconds)){
   P dc=CreateCompatibleDC(P.Zero),bmp=frame.GetHbitmap(Color.FromArgb(0)),old=SelectObject(dc,bmp);
   var dest=Location;var size=Size;var origin=Point.Empty;var blend=new Blend{alpha=255,format=1};
   bool shown=UpdateLayeredWindow(Handle,P.Zero,ref dest,ref size,dc,ref origin,0,ref blend,2);
   SelectObject(dc,old);DeleteObject(bmp);DeleteDC(dc);
   if(!drinking && reminder!=P.Zero && (shown||!Visible)){
    P done=reminder;reminder=P.Zero;
    if(Completed!=null)Completed(done);
    if(!Visible)timer.Stop();
   }
  }
 }
 protected override void Dispose(bool disposing){if(disposing){timer.Dispose();art.Dispose();}base.Dispose(disposing);}
}

class Art:IDisposable {
 readonly Bitmap bowl,plain;
 readonly WholeCat cat;
 public Art(string dir){
  cat=new WholeCat(dir);
  using(var full=new Bitmap(Path.Combine(dir,"plain.png"))){
   plain=new Bitmap(280,180,PixelFormat.Format32bppPArgb);
   using(var g=Graphics.FromImage(plain)){
    g.InterpolationMode=InterpolationMode.HighQualityBicubic;
    g.DrawImage(full,new Rectangle(0,0,280,180),79,70,1358,913,GraphicsUnit.Pixel);
   }
  }
  bowl=new Bitmap(Path.Combine(dir,"bowl.png"));
 }
 public void Dispose(){cat.Dispose();bowl.Dispose();plain.Dispose();}
 public static string CounterLabel(int s){
  switch(s){
   case -1:return "已暂停";case -2:return "午休中";case -3:return "休息日";
   case -4:return "已下班";case -5:return "未上班";case 0:return "喝水啦";
   default:return (s/60).ToString("00")+":"+(s%60).ToString("00");
  }
 }
 // Draw only glyphs on the plain glaze. No fill or border behind the text.
 static void DrawBowlTime(Graphics g,int seconds){
  var state=g.Save();
  float scale,sy;
  using(var matrix=g.Transform){var m=matrix.Elements;scale=m[0];sy=m[3];}
  g.ResetTransform();
  float cx=171*scale,cy=131.1f*sy;
  float wide=45*scale,high=15.7f*sy;
  string label=CounterLabel(seconds);
  float em=(seconds>=6000?12.1f:seconds>0?14.1f:12.2f)*scale;
  using(var text=new GraphicsPath())
  using(var face=new FontFamily(seconds>0?"Consolas":"Microsoft YaHei UI"))
  using(var fmt=StringFormat.GenericTypographic)
  using(var ink=new SolidBrush(seconds==0?Color.FromArgb(146,44,12):Color.FromArgb(16,44,61))){
   text.AddString(label,face,(int)FontStyle.Bold,em,PointF.Empty,fmt);
   RectangleF bounds=text.GetBounds();
   float fit=Math.Min(1,Math.Min((wide-3*scale)/bounds.Width,(high-3*sy)/bounds.Height));
   g.TranslateTransform(cx,cy);
   g.ScaleTransform(fit,fit);
   g.TranslateTransform(-bounds.Left-bounds.Width/2,-bounds.Top-bounds.Height/2);
   g.FillPath(ink,text);
  }
  g.Restore(state);
 }
 public Bitmap Draw(int width,int height,double time,double d,double awake,double rest,bool counter=true,int seconds=-1){
  var b=new Bitmap(width,height,PixelFormat.Format32bppPArgb);
  using(var g=Graphics.FromImage(b)){
   g.PixelOffsetMode=PixelOffsetMode.HighQuality;
   g.InterpolationMode=InterpolationMode.HighQualityBicubic;
   g.SmoothingMode=SmoothingMode.AntiAlias;
   g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
   g.ScaleTransform(width/200f,height/150f);
   bool sleeping=cat.Paint(g,time,d,awake,rest);
   if(counter){
    g.DrawImage(plain,new RectangleF(143,107,56,36),new RectangleF(0,0,280,180),GraphicsUnit.Pixel);
    DrawBowlTime(g,seconds);
   }else{
   var state=g.Save();
   using(var clip=new GraphicsPath()){
    clip.AddPolygon(new[]{new PointF(144,131),new PointF(150,115),new PointF(155,110),new PointF(162,107),new PointF(186,107),new PointF(198,116),new PointF(198,144),new PointF(144,144)});
    g.SetClip(clip);
   }
   g.DrawImage(bowl,new RectangleF(144,107,54,36),new RectangleF(1315,503,450,321),GraphicsUnit.Pixel);
   g.Restore(state);
   }
   cat.Sip(g);
   if(d>=2.8&&d<17.8){
    double cycle=(d-2.8)%3,phase=(cycle*2.65)%1;
    if(cycle<2.63&&phase>.36){
     float r=(float)((phase-.36)*17);
     using(var pen=new Pen(Color.FromArgb((int)(230*(1-phase)),255,255,255),1.2f))
       g.DrawEllipse(pen,167-r,117-r*.21f,2*r,.42f*r);
    }
   }
   if(sleeping){
    using(var font=new Font("Segoe UI",13,FontStyle.Bold,GraphicsUnit.Pixel)){
     for(int i=0;i<2;i++){
      double f=(time*.41+i*.5)%1;
      using(var brush=new SolidBrush(Color.FromArgb((int)(230*Math.Sin(f*Math.PI)),114,146,176)))
       g.DrawString("z",font,brush,115+(float)f*13,66-(float)f*37);
     }
    }
   }
  }
  return b;
 }
}
