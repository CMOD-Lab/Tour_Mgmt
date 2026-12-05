using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data.SqlClient;
using System.Linq;
using System.Web;
using System.Web.UI;
using System.Web.UI.WebControls;
using Azure.Identity;
using Azure.Storage.Blobs;

namespace Tour_Management
{
    public partial class AddTour : System.Web.UI.Page
    {
        protected void Page_Load(object sender, EventArgs e)
        {

        }
       
        protected async void Register_Click(object sender, EventArgs e)
        {
            SqlConnection conn = new SqlConnection(Environment.GetEnvironmentVariable("DB_CONNECTION_STRING"));
            conn.Open();
            string insertQuery = "insert into Tour(TOUR_NAME,PLACE,DAYS,PRICE,LOCATIONS,TOUR_INFO,pic) values(@TOUR_NAME,@PLACE,@DAYS,@PRICE,@LOCATIONS,@TOUR_INFO,@pic)";
            SqlCommand com = new SqlCommand(insertQuery, conn);
            
            com.Parameters.AddWithValue("@TOUR_NAME", tour_name.Text);
            com.Parameters.AddWithValue("@PLACE", place.Text);
            com.Parameters.AddWithValue("@DAYS", days.Text); 
            com.Parameters.AddWithValue("@PRICE", price.Text);
            com.Parameters.AddWithValue("@LOCATIONS", locations.Text);
            com.Parameters.AddWithValue("@TOUR_INFO", tour_info.Text);

            string blobName = Guid.NewGuid().ToString() + "_" + FileUpload1.FileName;
            var accountUrl = Environment.GetEnvironmentVariable("AZURE_STORAGE_ACCOUNT_URL");
            var containerName = Environment.GetEnvironmentVariable("BLOB_CONTAINER_NAME") ?? "uploads";
            var credential = new DefaultAzureCredential();
            var containerClient = new BlobContainerClient(new Uri(accountUrl + "/" + containerName), credential);
            using (var stream = FileUpload1.FileContent)
            {
                await containerClient.UploadBlobAsync(blobName, stream);
            }

             com.Parameters.AddWithValue("@pic", blobName);


            com.ExecuteNonQuery();
            Response.Write("ADD  Successful");
            //Response.Redirect("a.aspx");
            //Server.Transfer("a.aspx");
            conn.Close();
        }
    }
}