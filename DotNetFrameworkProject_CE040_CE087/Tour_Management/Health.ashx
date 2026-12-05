<%@ WebHandler Language="C#" Class="Tour_Management.Health" %>

using System;
using System.Web;

namespace Tour_Management
{
    public class Health : IHttpHandler
    {
        public void ProcessRequest(HttpContext context)
        {
            context.Response.ContentType = "application/json";
            context.Response.StatusCode = 200;
            context.Response.Write("{\"status\":\"Healthy\",\"timestamp\":\"" + DateTime.UtcNow.ToString("o") + "\"}");
        }

        public bool IsReusable
        {
            get { return true; }
        }
    }
}
