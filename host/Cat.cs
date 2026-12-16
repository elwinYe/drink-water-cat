using System;
using System.Drawing;
using System.Windows.Forms;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using P=System.IntPtr;

class Cat : Form {
 const string dll="flutter_windows.dll";
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
 struct Props {
  public string assets,icu,aot;
  public P entry;
  public int argc;
  public P argv;
  public int gpu,policy,accessibility,impeller,enable;
 }
 [DllImport(dll)] static extern P FlutterDesktopEngineCreate(ref Props props);
 [DllImport(dll)] static extern P FlutterDesktopViewControllerCreate(int w,int h,P engine);
 [DllImport(dll)] static extern P FlutterDesktopViewControllerGetView(P controller);
 [DllImport(dll)] static extern P FlutterDesktopViewGetHWND(P view);
 [DllImport(dll)] static extern void FlutterDesktopViewControllerDestroy(P controller);
 [DllImport("user32")] static extern P SetParent(P child,P parent);
 [DllImport("user32")] static extern bool MoveWindow(P h,int x,int y,int w,int height,bool repaint);
 [DllImport("user32")] static extern bool SetProcessDpiAwarenessContext(P context);
 [DllImport("user32")] static extern uint GetDpiForWindow(P hwnd);
 [DllImport("user32")] static extern void ReleaseCapture();
 [DllImport("user32")] static extern P SendMessage(P h,int m,P w,P l);
 [DllImport("user32")] static extern P SetFocus(P h);
 [DllImport(dll)] [return:MarshalAs(UnmanagedType.I1)] static extern bool FlutterDesktopViewControllerHandleTopLevelWindowProc(P controller,P hwnd,int message,P w,P l,out P result);
 [DllImport(dll)] static extern void FlutterDesktopViewControllerForceRedraw(P controller);
 P controller,child;
 NotifyIcon tray;
 Pet pet;
 bool petEnabled=false;
 void OpenPanel(){
  if(!Visible){anchor=new Point(pet.Right-px(332),pet.Top-px(235));Fit(332,238);Show();}
  Activate();FlutterDesktopViewControllerForceRedraw(controller);
 }
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool SetPropW(P handle,string key,P value);
 void Preview(){
  if(!petEnabled){OpenPanel();return;}
  pet.Drink();
 }
 Point anchor;
 string pos;
 int px(int n){return (int)Math.Round(n*GetDpiForWindow(Handle)/96.0);}
 void Fit(int w,int h){
  var r=Screen.FromPoint(anchor).WorkingArea;
  int a=px(w),b=px(h);
  Bounds=new Rectangle(Math.Max(r.Left,Math.Min(anchor.X,r.Right-a)), Math.Max(r.Top,Math.Min(anchor.Y,r.Bottom-b)),a,b);
  int d=px(22);
  using(var path=new System.Drawing.Drawing2D.GraphicsPath()){
   for(int i=0;i<4;i++)path.AddArc(i==1||i==2?a-d:0,i>1?b-d:0,d,d,180+90*i,90);
   path.CloseFigure(); Region=new Region(path);
  }
  if(child!=P.Zero) MoveWindow(child,0,0,a,b,true);
 }
 protected override bool ShowWithoutActivation {get{return true;}}
 protected override void WndProc(ref Message m){
  if(m.Msg==0x8100){
   if(m.WParam==P.Zero){Hide();return;}
   Fit(m.WParam.ToInt32(),m.LParam.ToInt32());if(!Visible)Show();return;
  }
  if(m.Msg==0x8104){
   int flags=m.WParam.ToInt32();
   petEnabled=(flags&1)!=0;pet.Interactive=(flags&2)!=0;
   pet.TopMost=(flags&8)!=0;pet.Counter=(flags&16)!=0;pet.LogicalWidth=m.LParam.ToInt32();pet.ResizePet();
   pet.Visible=petEnabled;
   if(petEnabled)Hide();else{Fit(174,64);Show();}
   return;
  }
  if(m.Msg==0x8105){if(m.WParam==P.Zero)Preview();else pet.Drink(m.WParam);return;}
  if(m.Msg==0x8106){pet.Seconds=m.WParam.ToInt32();return;}
  if(m.Msg==0x8101){
   ReleaseCapture();SendMessage(Handle,0xA1,(P)2,P.Zero);
   anchor=Location;
   Fit((int)Math.Round(Width*96.0/GetDpiForWindow(Handle)),(int)Math.Round(Height*96.0/GetDpiForWindow(Handle)));
   try{File.WriteAllLines(pos,new[]{Left.ToString(),Top.ToString()});}catch(IOException){}
   return;
  }
  if(m.Msg==0x8102){System.Media.SystemSounds.Asterisk.Play();return;}
  if(m.Msg==0x8103){Close();return;}
  P result;
  if(controller!=P.Zero && m.Msg!=16 && FlutterDesktopViewControllerHandleTopLevelWindowProc(controller,Handle,m.Msg,m.WParam,m.LParam,out result)){m.Result=result;return;}
  base.WndProc(ref m);
 }
 protected override void OnActivated(EventArgs e){base.OnActivated(e);if(child!=P.Zero)SetFocus(child);}
 Cat(){
  Text="喝水猫"; FormBorderStyle=FormBorderStyle.None;TopMost=true;ShowInTaskbar=false;
  StartPosition=FormStartPosition.Manual; AutoScaleMode=AutoScaleMode.None;
  BackColor=Color.FromArgb(249,250,245);
  var folder=Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"),"DrinkWaterCat");
  Directory.CreateDirectory(folder);
  pos=Path.Combine(folder,"position");
  var r=Screen.PrimaryScreen.WorkingArea;
  anchor=new Point(r.Right-px(205),r.Bottom-px(115));
  if(File.Exists(pos)){
   var s=File.ReadAllLines(pos);int x,y;
   if(s.Length==2&&int.TryParse(s[0],out x)&&int.TryParse(s[1],out y))anchor=new Point(x,y);
  }
  Fit(174,64);
  Environment.SetEnvironmentVariable("CAT_WINDOW",Handle.ToInt64().ToString());
  var props=new Props{assets=@"data\flutter_assets",icu=@"data\icudtl.dat",aot=@"data\app.so",policy=1};
  var engine=FlutterDesktopEngineCreate(ref props);
  if(engine==P.Zero)throw new Exception("Flutter engine failed");
  controller=FlutterDesktopViewControllerCreate(Width,Height,engine);
  if(controller==P.Zero)throw new Exception("Flutter view failed");
  child=FlutterDesktopViewGetHWND(FlutterDesktopViewControllerGetView(controller));
  SetParent(child,Handle);Fit(174,64); Shown+=delegate{FlutterDesktopViewControllerForceRedraw(controller);};
  var menu=new ContextMenuStrip();
  pet=new Pet(folder,OpenPanel,menu);
  pet.Completed=delegate(P id){
   long milliseconds=(DateTime.UtcNow.Ticks-621355968000000000L)/TimeSpan.TicksPerMillisecond;
   SetPropW(Handle,"DrinkWaterCat.EndTime",(P)milliseconds);
   SetPropW(Handle,"DrinkWaterCat.Finished",id);
  };
  menu.Items.Add("打开喝水猫",null,delegate{OpenPanel();});
  menu.Items.Add("预览擦爪和蹭脸",null,delegate{if(petEnabled)pet.Wash();else OpenPanel();});
  menu.Items.Add("预览喝水动画",null,delegate{Preview();});
  menu.Items.Add("回到右下角",null,delegate{
   pet.Home();pet.SavePlace();
   if(Visible){anchor=new Point(Screen.PrimaryScreen.WorkingArea.Right-Width-24,Screen.PrimaryScreen.WorkingArea.Bottom-Height-18);Location=anchor;}
  });
  menu.Items.Add("退出",null,delegate{Close();});
  tray=new NotifyIcon{Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath),Text=Text,ContextMenuStrip=menu,Visible=true};
  tray.DoubleClick+=delegate{menu.Items[0].PerformClick();};
 }
 protected override void OnFormClosed(FormClosedEventArgs e){
  pet.Dispose();tray.Dispose();var old=controller;controller=P.Zero;FlutterDesktopViewControllerDestroy(old);base.OnFormClosed(e);
 }
 [STAThread] static void Main(){
  bool first;
  using(var guard=new Mutex(true,"DrinkWaterCat_Desktop",out first)){
   if(!first)return;
   SetProcessDpiAwarenessContext((P)(-4));
   Application.EnableVisualStyles();
   Application.Run(new Cat());
  }
 }
}
